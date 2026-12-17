from alembic import op
import sqlalchemy as sa

revision = "0007_account_alerts"
down_revision = "0006_monthly_budget"
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table("accounts") as batch:
        batch.add_column(sa.Column("region", sa.String(7), nullable=True))
        batch.add_column(sa.Column("bill_alerts", sa.Boolean(), nullable=False, server_default=sa.true()))
        batch.add_column(sa.Column("budget_alerts", sa.Boolean(), nullable=False, server_default=sa.true()))
        batch.create_check_constraint("valid_region", "region IN ('north', 'central', 'south')")
    op.create_table(
        "alert_reads",
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id"), primary_key=True),
        sa.Column("alert_id", sa.String(100), primary_key=True),
    )


def downgrade():
    op.drop_table("alert_reads")
    with op.batch_alter_table("accounts") as batch:
        batch.drop_constraint("valid_region", type_="check")
        batch.drop_column("budget_alerts")
        batch.drop_column("bill_alerts")
        batch.drop_column("region")
