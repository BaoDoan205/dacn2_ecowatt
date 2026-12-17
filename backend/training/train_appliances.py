"""Train an appliance classification layer on the frozen MobileNetV2 backbone."""

import argparse
from collections import Counter
import csv
from io import BytesIO
import json
from pathlib import Path
import sys

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper
import onnxruntime as ort
from PIL import Image
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import StratifiedGroupKFold
from sklearn.preprocessing import StandardScaler

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from ai import APPLIANCE_CLASSES, MODEL_DIR, image_tensor, imagenet_suggestion


LABELS = APPLIANCE_CLASSES
METHOD = "ecowatt-mobilenetv2-appliances-v1"
BACKBONE = MODEL_DIR / "mobilenetv2-12.onnx"


def runtime(model):
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    return ort.InferenceSession(model.SerializeToString(), sess_options=options, providers=["CPUExecutionProvider"])


def photo_hash(content):
    with Image.open(BytesIO(content)) as image:
        thumbnail = np.asarray(image.convert("L").resize((9, 8), Image.Resampling.BILINEAR))
    return int.from_bytes(np.packbits(thumbnail[:, 1:] > thumbnail[:, :-1]).tobytes(), "big")


def read_dataset(directory):
    with (directory / "manifest.csv").open(encoding="utf-8", newline="") as file:
        manifest = list(csv.DictReader(file))
    rows = []
    hashes = []
    groups = []
    author_groups = {}

    for record in manifest:
        filename = record["file"]
        if record["category"] not in LABELS or Path(filename).name != filename:
            raise ValueError("Unexpected category or photo path in the manifest")
        path = directory / filename
        digest = photo_hash(path.read_bytes())
        if any((digest ^ previous).bit_count() <= 5 for previous in hashes):
            continue
        index = len(rows)
        author = record["author"].strip().casefold()
        groups.append(author_groups.setdefault(author, index))
        hashes.append(digest)
        rows.append(record)
    return rows, np.array(groups)


def features_for(directory, records):
    model = onnx.load(BACKBONE)
    head = model.graph.node[-1]
    if head.op_type != "Gemm" or head.output[0] != model.graph.output[0].name:
        raise ValueError("Expected MobileNetV2 to end in a Gemm classifier")
    model.graph.output.append(helper.make_tensor_value_info(head.input[0], TensorProto.FLOAT, [None, 1280]))
    extractor = runtime(model)
    imagenet = (MODEL_DIR / "imagenet-synset.txt").read_text(encoding="utf-8").splitlines()
    synsets = [label.split()[0] for label in imagenet]
    embeddings, baseline = [], []
    for start in range(0, len(records), 8):
        batch = records[start:start + 8]
        images = np.concatenate([image_tensor((directory / row["file"]).read_bytes()) for row in batch])
        logits, features = extractor.run(None, {extractor.get_inputs()[0].name: images})
        embeddings.extend(features)
        baseline.extend(imagenet_suggestion(row, synsets).category or "other" for row in logits)
    return np.stack(embeddings), np.array(baseline)


def predict(probabilities, threshold, margin):
    best = np.argmax(probabilities, axis=1)
    ordered = np.sort(probabilities, axis=1)
    accepted = (ordered[:, -1] >= threshold) & (ordered[:, -1] - ordered[:, -2] >= margin)
    return np.where(accepted, np.array(LABELS)[best], "other")


def metrics(expected, predicted):
    matrix = {
        label: {guess: int(((expected == label) & (predicted == guess)).sum()) for guess in LABELS}
        for label in LABELS
    }
    recalls = {label: matrix[label][label] / sum(matrix[label].values()) for label in LABELS}
    shown = predicted != "other"
    return {
        "balanced_accuracy": float(np.mean(list(recalls.values()))),
        "known_recall": float(np.mean([recalls[label] for label in LABELS if label != "other"])),
        "precision_when_shown": float(np.mean(expected[shown] == predicted[shown])) if shown.any() else 0.0,
        "wrong_suggestions": int(np.sum(shown & (expected != predicted))),
        "recall_by_class": recalls,
        "confusion_matrix": matrix,
    }


def export_model(path, classifier, scaler):
    model = onnx.load(BACKBONE)
    head = model.graph.node[-1]
    weight = classifier.coef_ / scaler.scale_
    bias = classifier.intercept_ - weight @ scaler.mean_
    for initializer in model.graph.initializer:
        if initializer.name == head.input[1]:
            initializer.CopyFrom(numpy_helper.from_array(weight.astype(np.float32), head.input[1]))
        elif initializer.name == head.input[2]:
            initializer.CopyFrom(numpy_helper.from_array(bias.astype(np.float32), head.input[2]))
    model.graph.output[0].type.tensor_type.shape.dim[1].dim_value = len(LABELS)
    helper.set_model_props(model, {"method": METHOD, "classes": ",".join(LABELS)})
    onnx.checker.check_model(model)
    onnx.save(model, path)


def train(dataset, output):
    records, groups = read_dataset(dataset)
    expected = np.array([row["category"] for row in records])
    print(f"After near-duplicate filtering: {dict(Counter(expected))}", flush=True)
    if any(sum(expected == label) < 30 for label in LABELS):
        raise SystemExit("Need at least 30 distinct photos in each class, including other.")

    folds = list(StratifiedGroupKFold(n_splits=5, shuffle=True, random_state=82).split(expected, expected, groups))
    test, validation = folds[0][1], folds[1][1]
    train_rows = np.setdiff1d(np.arange(len(expected)), np.concatenate([test, validation]))
    if any(np.sum(expected[split] == label) < 5 for split in (train_rows, validation, test) for label in LABELS):
        raise SystemExit("Too few photos in a grouped split. Add photos from more distinct authors.")

    embeddings, baseline = features_for(dataset, records)
    scaler = StandardScaler().fit(embeddings[train_rows])
    classifier = LogisticRegression(C=.1, class_weight="balanced", max_iter=500)
    classifier.fit(scaler.transform(embeddings[train_rows]), expected[train_rows])
    if tuple(classifier.classes_) != LABELS:
        raise ValueError("Unexpected classifier label order")

    probs = classifier.predict_proba(scaler.transform(embeddings[validation]))
    options = []
    for threshold in (.45, .50, .55, .60, .65, .70, .75, .80, .85, .90, .95):
        for margin in (.05, .10, .15, .20):
            result = metrics(expected[validation], predict(probs, threshold, margin))
            options.append((result["precision_when_shown"] >= .90, result["balanced_accuracy"],
                            result["precision_when_shown"], threshold, margin))
    _, _, _, threshold, margin = max(options)
    test_probs = classifier.predict_proba(scaler.transform(embeddings[test]))
    previous = metrics(expected[test], baseline[test])
    candidate = metrics(expected[test], predict(test_probs, threshold, margin))
    passed = (
        candidate["balanced_accuracy"] > previous["balanced_accuracy"]
        and candidate["known_recall"] > previous["known_recall"]
        and candidate["precision_when_shown"] >= .85
        and candidate["wrong_suggestions"] <= previous["wrong_suggestions"]
    )
    output.mkdir(parents=True, exist_ok=True)
    export_model(output / "ecowatt-appliances.onnx", classifier, scaler)
    config = {"method": METHOD, "classes": LABELS, "threshold": threshold, "margin": margin}
    report = {
        "config": config,
        "counts": {name: dict(Counter(expected[indices])) for name, indices in
                   (("train", train_rows), ("validation", validation), ("test", test))},
        "baseline": previous, "candidate": candidate, "integration_gate_passed": passed,
    }
    for name, contents in (("appliance-model.json", config), ("evaluation.json", report)):
        (output / name).write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")
    with (output / "splits.csv").open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=("split", *records[0]))
        writer.writeheader()
        for name, indices in (("train", train_rows), ("validation", validation), ("test", test)):
            writer.writerows({"split": name, **records[index]} for index in indices)
    print(json.dumps(report, indent=2), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    train(args.dataset, args.output)
