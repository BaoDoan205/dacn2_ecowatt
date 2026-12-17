from alembic import op
import sqlalchemy as sa

revision = "0005_device_preferred_period"
down_revision = "0004_electricity_bills"
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table("devices") as batch:
        batch.add_column(sa.Column("preferred_period", sa.String(16), nullable=True))
        batch.create_check_constraint(
            "valid_preferred_period", "preferred_period IN ('overnight', 'evening', 'daytime')",
        )


def downgrade():
    with op.batch_alter_table("devices") as batch:
        batch.drop_constraint("valid_preferred_period", type_="check")
        batch.drop_column("preferred_period")
