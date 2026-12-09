from unittest.mock import patch

from flask_jwt_extended import create_access_token

from app.database.database import db
from app.models.celda import Celda


def _headers_auth(cliente_con_bd):
    with cliente_con_bd.application.app_context():
        token = create_access_token(identity="1", additional_claims={"rol": "administrador"})
    return {"Authorization": f"Bearer {token}"}


def test_asignar_celda_ya_ocupada_no_modifica_ni_emite_ws(cliente_con_bd):
    """Ocupar una celda que ya está ocupada responde 400, no cambia nada y no emite WebSocket."""
    # Arrange
    celda = Celda(
        codigo_celda="OP-01",
        tipo_celda="operativas",
        ocupada=True,
        estado="ocupado",
        placa="OLD123",
    )
    db.session.add(celda)
    db.session.commit()
    celda_id = celda.id
    headers = _headers_auth(cliente_con_bd)

    # Act
    with patch("app.routes.celdas.socketio.emit") as mock_ws_emit:
        resp = cliente_con_bd.post(
            f"/api/admin/celdas/{celda_id}/ocupar",
            json={"placa": "NEW999"},
            headers=headers,
        )

    # Assert
    assert resp.status_code == 400
    assert "ya se encuentra ocupada" in resp.get_json()["error"]
    celda_bd = db.session.get(Celda, celda_id)
    assert celda_bd.ocupada is True
    assert celda_bd.placa == "OLD123"  # no se pisó la placa del vehículo que ya estaba
    mock_ws_emit.assert_not_called()