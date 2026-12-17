from alembic import op
import sqlalchemy as sa

revision = "0006_monthly_budget"
down_revision = "0005_device_preferred_period"
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table("accounts") as batch:
        batch.add_column(sa.Column("monthly_budget_vnd", sa.Integer(), nullable=True))
        batch.create_check_constraint("valid_monthly_budget", "monthly_budget_vnd BETWEEN 1 AND 1000000000")


def downgrade():
    with op.batch_alter_table("accounts") as batch:
        batch.drop_constraint("valid_monthly_budget", type_="check")
        batch.drop_column("monthly_budget_vnd")
