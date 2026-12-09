from app.database.database import db


class PruebaMigracion(db.Model):
    """Tabla inocua usada para validar el pipeline de migraciones (CI/CD)."""

    __tablename__ = 'pruebas_migracion'

    id = db.Column(db.Integer, primary_key=True)
    descripcion = db.Column(db.String(150), nullable=False)
    creado_en = db.Column(db.DateTime, nullable=False, server_default=db.func.now())

    def __repr__(self):
        return f"<PruebaMigracion {self.id}: {self.descripcion}>"
