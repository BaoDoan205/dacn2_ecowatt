from alembic import op
import sqlalchemy as sa

revision = "0002_usage_history"
down_revision = "0001_core"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("devices", sa.Column("archived", sa.Boolean(), nullable=False, server_default=sa.false()))
    with op.batch_alter_table("accounts") as batch:
        batch.add_column(sa.Column("rate_vnd", sa.Numeric(9, 2), nullable=True))
        batch.create_check_constraint("valid_rate", "rate_vnd BETWEEN 0 AND 1000000")
    op.create_table(
        "usage_logs",
        sa.Column("device_id", sa.String(36), sa.ForeignKey("devices.id"), primary_key=True),
        sa.Column("day", sa.Date(), primary_key=True),
        sa.Column("minutes", sa.Integer(), nullable=False),
        sa.Column("watts", sa.Numeric(9, 2), nullable=False),
        sa.CheckConstraint("minutes BETWEEN 0 AND 1440", name="valid_usage_minutes"),
        sa.CheckConstraint("watts > 0 AND watts <= 100000", name="valid_usage_watts"),
    )
    op.create_index("ix_usage_logs_day", "usage_logs", ["day"])


def downgrade():
    op.drop_table("usage_logs")
    with op.batch_alter_table("accounts") as batch:
        batch.drop_constraint("valid_rate", type_="check")
        batch.drop_column("rate_vnd")
    op.drop_column("devices", "archived")
