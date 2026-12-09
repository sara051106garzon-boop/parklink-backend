from flask_jwt_extended import create_access_token

from app.models.visitante import Visitante


def _headers_auth(cliente_con_bd):
    with cliente_con_bd.application.app_context():
        token = create_access_token(identity="1", additional_claims={"rol": "vigilante"})
    return {"Authorization": f"Bearer {token}"}


def test_crear_y_consultar_visitante(cliente_con_bd):
    """Un visitante registrado por el vigilante se guarda y aparece en el listado."""
    # Arrange
    headers = _headers_auth(cliente_con_bd)
    payload = {
        "nombre_completo": "Carlos Perez",
        "documento": "1020304050",
        "placa_vehiculo": "XYZ987",
        "area_visitada": "Sistemas",
        "motivo_visita": "Reunión de soporte",
    }

    # Act
    resp_post = cliente_con_bd.post("/api/vigilante/visitantes", json=payload, headers=headers)
    resp_get = cliente_con_bd.get("/api/vigilante/visitantes", headers=headers)

    # Assert
    assert resp_post.status_code == 201
    assert resp_post.get_json() == {"mensaje": "Visitante registrado correctamente"}
    assert Visitante.query.count() == 1

    assert resp_get.status_code == 200
    visitantes = resp_get.get_json()
    assert len(visitantes) == 1
    assert visitantes[0]["nombre_completo"] == "Carlos Perez"
    assert visitantes[0]["documento"] == "1020304050"
    assert visitantes[0]["area_visitada"] == "Sistemas"