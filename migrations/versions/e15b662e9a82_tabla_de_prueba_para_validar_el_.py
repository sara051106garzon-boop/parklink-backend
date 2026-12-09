"""Tabla de prueba para validar el pipeline de migraciones

Crea la tabla `pruebas_migracion`, usada solo para verificar de punta a punta
el workflow de despliegue de migraciones. Es aditiva e inocua para la app.

Revision ID: e15b662e9a82
Revises: c3d8e5f7a9b1
Create Date: 2026-12-09 14:00:55.000917

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'e15b662e9a82'
down_revision = 'c3d8e5f7a9b1'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'pruebas_migracion',
        sa.Column('id', sa.Integer(), autoincrement=True, nullable=False),
        sa.Column('descripcion', sa.String(length=150), nullable=False),
        sa.Column('creado_en', sa.DateTime(), server_default=sa.func.now(), nullable=False),
        sa.PrimaryKeyConstraint('id'),
    )


def downgrade():
    op.drop_table('pruebas_migracion')
