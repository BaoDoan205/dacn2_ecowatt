from alembic import op
import sqlalchemy as sa

revision = "0003_ocr_recommendations"
down_revision = "0002_usage_history"
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table("devices") as batch:
        batch.add_column(sa.Column("power_source", sa.String(16), nullable=False, server_default="manual"))
        batch.create_check_constraint("valid_power_source", "power_source IN ('manual', 'ocr_confirmed')")
    op.create_table(
        "recommendation_actions",
        sa.Column("device_id", sa.String(36), sa.ForeignKey("devices.id"), primary_key=True),
        sa.Column("rule", sa.String(32), primary_key=True),
        sa.Column("applied", sa.Boolean(), nullable=False),
    )


def downgrade():
    op.drop_table("recommendation_actions")
    with op.batch_alter_table("devices") as batch:
        batch.drop_constraint("valid_power_source", type_="check")
        batch.drop_column("power_source")
