from alembic import op
import sqlalchemy as sa

revision = "0001_core"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "accounts",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("email", sa.String(254), nullable=False, unique=True),
        sa.Column("name", sa.String(80), nullable=False),
        sa.Column("password_hash", sa.String(), nullable=False),
    )
    op.create_table(
        "login_sessions",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id"), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_login_sessions_account_id", "login_sessions", ["account_id"])
    op.create_table(
        "devices",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id"), nullable=False),
        sa.Column("name", sa.String(80), nullable=False),
        sa.Column("category", sa.String(24), nullable=False),
        sa.Column("room", sa.String(60), nullable=False),
        sa.Column("watts", sa.Numeric(9, 2), nullable=False),
        sa.Column("minutes", sa.Integer(), nullable=True),
        sa.Column("inverter", sa.Boolean(), nullable=False),
        sa.CheckConstraint("watts > 0 AND watts <= 100000", name="valid_watts"),
        sa.CheckConstraint("minutes BETWEEN 0 AND 1440", name="valid_minutes"),
    )
    op.create_index("ix_devices_account_id", "devices", ["account_id"])


def downgrade():
    op.drop_table("devices")
    op.drop_table("login_sessions")
    op.drop_table("accounts")
