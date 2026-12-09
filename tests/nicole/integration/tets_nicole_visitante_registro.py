from flask_jwt_extended import create_access_token

from app.database.database import db
from app.models.log_auditoria import LogAuditoria


def _headers_auth(cliente_con_bd):
    with cliente_con_bd.application.app_context():
        token = create_access_token(identity="1", additional_claims={"rol": "administrador"})
    return {"Authorization": f"Bearer {token}"}


def test_filtrar_logs_nivel_advertencia_y_texto_novedad(cliente_con_bd):
    """Filtrar por severidad 'advertencia' y término 'Novedad' devuelve solo el log que cumple ambos."""
    # Arrange
    db.session.add_all([
        LogAuditoria(nivel="advertencia", modulo="Porteria",
                     descripcion="Novedad en porteria principal"),   # cumple nivel y texto
        LogAuditoria(nivel="advertencia", modulo="Accesos",
                     descripcion="Intento de acceso denegado"),      # nivel sí, texto no
        LogAuditoria(nivel="info", modulo="Porteria",
                     descripcion="Novedad sin relevancia"),          # texto sí, nivel no
    ])
    db.session.commit()
    headers = _headers_auth(cliente_con_bd)

    # Act
    resp = cliente_con_bd.get(
        "/api/admin/logs",
        query_string={"severidad": "advertencia", "termino": "Novedad"},
        headers=headers,
    )

    # Assert
    assert resp.status_code == 200
    registros = resp.get_json()
    assert len(registros) == 1
    assert registros[0]["nivel"] == "advertencia"
    assert registros[0]["descripcion"] == "Novedad en porteria principal"