from flask_jwt_extended import create_access_token

from app.database.database import db


def _headers_auth(cliente_con_bd):
    with cliente_con_bd.application.app_context():
        token = create_access_token(identity="1", additional_claims={"rol": "administrador"})
    return {"Authorization": f"Bearer {token}"}


def test_celda_inexistente_retorna_404_y_no_modifica_la_base(cliente_con_bd):
    """Ocupar una celda que no existe responde 404 y no deja cambios pendientes en la sesión."""
    # Arrange
    id_inexistente = 999999
    headers = _headers_auth(cliente_con_bd)

    # Act
    resp = cliente_con_bd.post(
        f"/api/admin/celdas/{id_inexistente}/ocupar",
        json={"placa": "ABC123"},  # sin placa respondería 400 antes de buscar la celda
        headers=headers,
    )

    # Assert
    assert resp.status_code == 404
    assert resp.get_json().get("error") == "La celda especificada no existe."
    assert len(db.session.new) == 0
    assert len(db.session.dirty) == 0