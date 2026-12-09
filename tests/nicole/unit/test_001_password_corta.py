from app.database.database import db
from app.models.usuario import RolEnum, Usuario


def test_cambio_password_corta_rechazado(cliente_con_bd):
    """Una contraseña nueva de menos de 8 caracteres se rechaza y no cambia el hash guardado."""
    # Arrange: usuario real (con hash Bcrypt) y token obtenido por login
    password_actual = "Parklink2026*"
    usuario = Usuario(
        nombre_completo="Nicole Test",
        correo="nicole.test@parklink.local",
        rol=RolEnum.USUARIO,
        activo=True,
    )
    usuario.password = password_actual
    db.session.add(usuario)
    db.session.commit()
    hash_antes = usuario.password_hash

    login = cliente_con_bd.post(
        "/api/auth/login",
        json={"correo": "nicole.test@parklink.local", "password": password_actual},
    )
    cabeceras = {"Authorization": f"Bearer {login.get_json()['token']}"}

    # Act
    resp = cliente_con_bd.put(
        "/api/usuario/cambiar-password",
        json={"password_actual": password_actual, "password_nueva": "123"},
        headers=cabeceras,
    )

    # Assert
    assert resp.status_code == 400
    assert resp.get_json() == {
        "error": "La nueva contraseña debe tener al menos 8 caracteres"
    }
    assert db.session.get(Usuario, usuario.id).password_hash == hash_antes