# tests/sara/integration/test_025_health.py
"""INTEGRATION 025 · GET /health · La app responde que está en línea."""


def test_health_responde_200_con_datos_del_proyecto(cliente_con_bd):
    """GET /health debe ejecutar SELECT 1 y responder {"status": "ok"}."""
    # Arrange
    ruta = "/health"

    # Act
    respuesta = cliente_con_bd.get(ruta)
    cuerpo = respuesta.get_json()

    # Assert
    assert respuesta.status_code == 200
    assert cuerpo == {"status": "ok"}
