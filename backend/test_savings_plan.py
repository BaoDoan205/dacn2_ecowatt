from decimal import Decimal
from fractions import Fraction
from itertools import product

from savings_plan import ReductionProfile, optimize


def test_optimizer_matches_exhaustive_search_under_caps_and_short_use():
    profiles = [
        ReductionProfile("ac", "Điều hòa", "Phòng ngủ", "history", 3,
                         [(Decimal(1800), 1), (Decimal(1800), 4), (Decimal(1800), 0)], 4, Fraction(1, 5)),
        ReductionProfile("fan", "Quạt", "Bếp", "planned", 0, [(Decimal(500), 30)], 3, None),
        ReductionProfile("tv", "TV", "Khách", "planned", 0, [(Decimal(300), 30)], 5, None),
    ]
    options = [
        (sum(minutes), sum(profile.savings(minute, 7) for profile, minute in zip(profiles, minutes, strict=True)))
        for minutes in product(*(range(profile.max_minutes + 1) for profile in profiles))
    ]
    for target in (Fraction(1, 100), Fraction(1, 10), Fraction(3, 10), Fraction(2)):
        actions, saved = optimize(profiles, 7, target)
        choices = [minutes for minutes, potential in options if potential >= target]
        assert all(action.reduction_minutes <= next(p.max_minutes for p in profiles if p.device_id == action.device_id)
                   for action in actions)
        if choices:
            assert saved >= target
            assert sum(action.reduction_minutes for action in actions) == min(choices)
        else:
            assert saved == max(potential for _, potential in options)
