from alembic import op
import sqlalchemy as sa

revision = "0004_electricity_bills"
down_revision = "0003_ocr_recommendations"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "electricity_bills",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id"), nullable=False),
        sa.Column("period", sa.Date(), nullable=False),
        sa.Column("due_on", sa.Date(), nullable=False),
        sa.Column("kwh", sa.Numeric(10, 2), nullable=False),
        sa.Column("amount_vnd", sa.Integer(), nullable=False),
        sa.Column("paid", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.UniqueConstraint("account_id", "period", name="unique_bill_period"),
        sa.CheckConstraint("amount_vnd >= 0", name="valid_bill_amount"),
        sa.CheckConstraint("kwh >= 0", name="valid_bill_energy"),
        sa.CheckConstraint("due_on >= period", name="valid_bill_due_date"),
    )


def downgrade():
    op.drop_table("electricity_bills")
