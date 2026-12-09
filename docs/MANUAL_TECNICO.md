<!-- PORTADA -->
MANUAL TÉCNICO
ParkLink — Sistema de Gestión de Parqueaderos
Configuración, instalación, operación y arquitectura del back-end
Proyecto: ParkLink
MATERIA: Proyecto Formativo – Desarrollo de Software
Diciembre de 2026
<!-- FIN_PORTADA -->

<!-- PAGEBREAK -->

# CONTENIDO

1. Objetivos
2. Alcance
3. Requerimientos Técnicos
4. Herramientas Utilizadas para el Desarrollo
5. Instalación
6. Configuración
7. Diseño de la Arquitectura Física
8. Usuarios
9. Contingencias y Soluciones
10. Anexo A. Control del documento

---

# 1. Objetivos

## 1.1 Objetivo general

Documentar de forma completa, verificable y reproducible la instalación, configuración, operación, arquitectura física y administración de usuarios del back-end de ParkLink, de modo que un desarrollador, administrador de sistemas o integrante de soporte pueda desplegar y mantener el servicio sin depender del conocimiento tácito del equipo original.

## 1.2 Objetivos específicos

1. Describir los requerimientos mínimos de hardware y software para el entorno de desarrollo local y para los servidores de staging y producción en AWS EC2.
2. Documentar el procedimiento real de instalación del repositorio `parklink-backend`: clonación, entorno virtual, dependencias del sistema, variables de entorno, creación de la base de datos MySQL, migraciones Alembic, carga inicial de datos y arranque del servicio.
3. Explicar la configuración de la aplicación (Flask, SQLAlchemy, JWT, CORS, correo), de la base de datos MySQL, de Git/GitHub Actions, de systemd, de Nginx y de la alternativa con Docker Compose, indicando cuándo y cómo se usa cada comando.
4. Representar la arquitectura física de los ambientes de desarrollo, staging (`18.227.214.197`) y producción (`3.138.221.70`), con nombres de equipos, ubicación lógica en la nube, direcciones IP, puertos, dependencias externas e interrelaciones de conexión.
5. Identificar los usuarios de base de datos, de sistema operativo y de aplicación, delimitando sus grupos, privilegios y mecanismos de verificación.
6. Enlistar las contingencias más probables durante la instalación, el despliegue, las migraciones y la operación, junto con su solución recomendada y las prácticas de prevención.

# 2. Alcance

## 2.1 Límites del documento

Este manual cubre exclusivamente el **back-end** del proyecto ParkLink alojado en el repositorio `sara051106garzon-boop/parklink-backend`: código Flask, modelos SQLAlchemy, migraciones Alembic, pruebas automatizadas, scripts de aprovisionamiento, workflows de GitHub Actions y archivos de despliegue (`Dockerfile`, `docker-compose.yml`, unidad systemd y configuración de Nginx descrita en el repositorio).

El documento **no** cubre el desarrollo ni el despliegue del frontend (aplicación Flutter en Vercel), la administración de la cuenta de AWS, la facturación de AWS, la configuración de un dominio propio ni la gestión de certificados TLS ante una entidad certificadora. Cuando el repositorio no fija un dato (por ejemplo, la región de AWS, el nombre exacto del usuario MySQL de producción o el nombre DNS de la instancia), el manual lo señala expresamente como **parámetro configurable** y explica cómo verificarlo en el código o en el servidor.

El repositorio conserva dos esquemas de despliegue: el esquema actual basado en **systemd + Nginx + MySQL local** (usado por los workflows `despliegue.yml` y `migraciones.yml`, con ruta base `/opt/flaskapp`) y el esquema alternativo basado en **Docker Compose** (`Dockerfile` y `docker-compose.yml`). Este manual documenta el primero como vía principal de producción y el segundo como alternativa reproducible/local.

## 2.2 Público objetivo

- Desarrolladores que se incorporan al proyecto y necesitan ejecutar el back-end en su equipo.
- Administradores de sistemas y perfiles DevOps responsables de las instancias EC2, del servicio `flaskapp`, de Nginx y de los respaldos.
- Personal de soporte técnico que atiende incidentes de disponibilidad, autenticación, conexión a base de datos o migraciones.

## 2.3 Conocimientos básicos requeridos

- Manejo de línea de comandos en Linux (Ubuntu) y, para el entorno local, en Windows PowerShell o macOS/Linux.
- Nociones de Python, entornos virtuales (`venv`) y `pip`.
- Fundamentos de Flask, SQLAlchemy y migraciones de base de datos (Alembic).
- Conocimientos básicos de MySQL: creación de bases de datos, usuarios, privilegios y respaldos.
- Uso de Git y GitHub (ramas, commits, Pull Requests, Actions y Secrets).
- Nociones de redes: direcciones IP, puertos TCP, SSH, proxy inverso y DNS.
- Lectura de archivos YAML (workflows de GitHub Actions, Docker Compose) e INI (unidades systemd, configuración de Nginx).

# 3. Requerimientos Técnicos

## 3.1 Requerimientos Mínimos de Hardware

La siguiente tabla distingue el equipo de desarrollo del servidor. Los valores de servidor se derivan de la guía de despliegue del repositorio (`t3.small` como mínimo y `t3.medium` como recomendado, disco gp3 de 20–30 GiB).

| Entorno | Procesador | Memoria RAM mínima | Disco duro | Observaciones |
| :--- | :--- | :--- | :--- | :--- |
| Desarrollo local | 2 núcleos (x86_64) | 4 GB (8 GB recomendado) | 10 GB libres | Debe poder ejecutar Python, MySQL/XAMPP, el navegador y el frontend local. |
| Staging (AWS EC2) | 2 vCPU (`t3.small`) | 2 GB | 20–30 GiB gp3 | Suficiente para Flask/Gunicorn, MySQL y Nginx sin Docker. |
| Producción (AWS EC2) | 2 vCPU (`t3.medium` recomendado) | 4 GB recomendado | 30 GiB gp3 | Mayor margen para tráfico real, backups y picos de conexiones. |
| Producción con Docker Compose | 2 vCPU (`t3.medium`) | 4 GB | 30 GiB gp3 | El propio `docker-compose.yml` limita el buffer pool de MySQL a 64 MB para cuidar la RAM. |

Notas de fidelidad:

- El repositorio no impone un modelo de CPU ni una región de AWS; los valores anteriores provienen de la guía de despliegue y de los comentarios del `docker-compose.yml` (instancia de 2 GB).
- El disco debe dimensionarse por encima del mínimo porque las imágenes de Docker, las dependencias de Python y los respaldos comprimidos de MySQL (`/opt/flaskapp/backups/*.sql.gz`) consumen espacio. El workflow de migraciones conserva los 10 respaldos más recientes.

## 3.2 Requerimientos Mínimos de Software

| Requisito | Valor |
| :--- | :--- |
| Privilegios de Administrador | **Sí** en el servidor (instalación de paquetes, MySQL, systemd, Nginx, firewall). **No** en el equipo de desarrollo, salvo para instalar Python o MySQL/XAMPP. |
| Sistema Operativo (servidor) | Ubuntu Server 22.04 LTS o 24.04 LTS, 64-bit x86. El usuario SSH esperado por los workflows es `ubuntu`. |
| Sistema Operativo (desarrollo) | Windows 10/11, macOS 12+ o una distribución Linux moderna. |
| Runtime principal | Python 3.11 (imagen `python:3.11-slim` del `Dockerfile`); la suite de CI usa Python 3.12. Se recomienda 3.11 o superior en local. |
| Gestor de paquetes Python | `pip` y `venv` (`python3-venv` en Ubuntu). |
| Base de datos | MySQL 8.0 (servidor local en la EC2 o contenedor `mysql:8.0` en el esquema Docker). |
| Servidor de aplicación | Gunicorn 23.0.0 con worker `gthread` (producción) o `python run.py` (desarrollo). |
| Proxy inverso | Nginx (escucha en 80/443 y reenvía a `127.0.0.1:5000`). |
| Servicios del sistema | `systemd` (unidad `flaskapp.service`), `mysql`, `nginx`, `ssh`. |
| Dependencias de compilación | `build-essential`, `pkg-config`, `default-libmysqlclient-dev` (necesarias para `mysqlclient`). |
| Utilidades de operación | `git`, `curl`, `gzip`, `rsync`, `mysql-client`/`mysqldump`, `openssh-client`. |
| Herramientas opcionales | Docker Engine 24+ y Docker Compose v2 (alternativa), GitHub CLI (`gh`), AWS CLI (respaldos en S3). |
| Conectividad | Salida a Internet para `apt`, PyPI, GitHub y, si se configura, SMTP (puerto 465) y S3. |
| Navegador | Cualquier navegador moderno para consumir la API y el frontend. |

# 4. Herramientas Utilizadas para el Desarrollo

Las versiones corresponden a `requirements.txt`, `Dockerfile` y a los workflows del repositorio.

| Herramienta | Descripción | Motivo por el cual se utilizó |
| :--- | :--- | :--- |
| Python 3.11 / 3.12 | Lenguaje de programación del back-end. | Es el runtime del proyecto; el `Dockerfile` fija 3.11 y la acción de pruebas usa 3.12. |
| Flask 3.1.3 | Microframework web WSGI. | Define la aplicación, los blueprints `/api/*` y el endpoint `/health`. |
| SQLAlchemy 2.0.51 + Flask-SQLAlchemy 3.1.1 | ORM y capa de acceso a datos. | Modela las 12 tablas del dominio (más una tabla de prueba para el pipeline de migraciones) y gestiona sesiones, pool y transacciones. |
| Flask-Migrate 4.1.0 + Alembic 1.18.4 | Versionado del esquema de base de datos. | Permite aplicar migraciones reproducibles (`flask db upgrade`) y revertirlas. |
| Flask-JWT-Extended 4.7.4 | Autenticación basada en JSON Web Tokens. | Emite tokens de 8 horas con claims de correo y rol, y protege las rutas. |
| Flask-Bcrypt 1.0.1 + bcrypt 5.0.0 | Hash de contraseñas con bcrypt (`$2b$...`). | Evita almacenar contraseñas en texto plano y aplica el límite de 72 bytes de bcrypt. |
| Flask-Cors 6.0.1 | Control de acceso HTTP entre orígenes. | Permite que el frontend en Vercel y el entorno local consuman `/api/*`. |
| Flask-SocketIO 5.7.0 + gevent 25.9.1 | WebSockets y notificaciones en tiempo real. | Notifica cambios de estado de celdas y eventos del parqueadero. |
| PyMySQL 1.2.0 / mysqlclient 2.2.8 | Drivers de conexión a MySQL. | PyMySQL se usa desde SQLAlchemy; mysqlclient se compila para compatibilidad con MySQL. |
| Gunicorn 23.0.0 | Servidor WSGI de producción. | Ejecuta `wsgi:app` con worker `gthread` (2 workers, 100 hilos, timeout 120 s). |
| MySQL 8.0 | Sistema gestor de base de datos relacional. | Persistencia de usuarios, vehículos, celdas, accesos, turnos, reservas, alertas y auditoría. |
| Nginx | Servidor web y proxy inverso. | Publica el puerto 80/443 y reenvía a Gunicorn en `127.0.0.1:5000`, incluyendo WebSockets. |
| systemd | Gestor de servicios de Linux. | Mantiene `flaskapp` activo, lo reinicia si falla y carga `/opt/flaskapp/.env`. |
| Docker + Docker Compose | Contenedores y orquestación local/servidor. | Alternativa reproducible que empaqueta la app y MySQL con aislamiento por entorno. |
| Git + GitHub | Control de versiones y colaboración. | Ramas por integrante, Pull Requests y trazabilidad de cambios. |
| GitHub Actions | Integración y despliegue continuos. | Ejecuta `pytest`, sincroniza `/opt/flaskapp/app`, reinicia el servicio y aplica migraciones con respaldo y rollback. |
| pytest 9.1.1 | Framework de pruebas. | 46 archivos y 55 funciones de prueba en categorías `unit`, `integration` y `e2e` sobre SQLite en memoria. |
| OpenSSH + rsync | Acceso remoto y sincronización de archivos. | Los workflows se conectan por SSH y sincronizan el código sin tocar `.env`, `venv` ni `backups`. |
| GitHub CLI (`gh`) | Cliente de GitHub por línea de comandos. | `cargar-secrets.ps1` lo usa para cargar los secrets de cada Environment. |
| Flask-Mailman 1.1.1 | Envío de correo. | Notificaciones y recuperación de cuenta mediante SMTP (opcional). |
| openpyxl 3.1.5 + reportlab 5.1.0 | Generación de Excel y PDF. | Exportación de reportes de historial desde `/api/reportes`. |
| curl | Cliente HTTP. | Verificación de `/health` y de endpoints en servidores y workflows. |
| AWS EC2 | Infraestructura de cómputo en la nube. | Hospeda las instancias de staging y producción. |

# 5. Instalación

El repositorio ofrece dos caminos: instalación local para desarrollo y aprovisionamiento en EC2 para staging/producción. Ambos comparten el mismo código y las mismas migraciones.

## 5.1 Instalación en el entorno local

### 5.1.1 Clonar el repositorio

```bash
git clone https://github.com/sara051106garzon-boop/parklink-backend.git
cd parklink-backend
```

### 5.1.2 Crear y activar el entorno virtual

```bash
python -m venv venv

# Windows (PowerShell)
venv\Scripts\Activate.ps1

# Linux / macOS
source venv/bin/activate
```

### 5.1.3 Instalar dependencias del sistema

En Ubuntu/Debian son necesarias para compilar `mysqlclient`:

```bash
sudo apt update
sudo apt install -y build-essential pkg-config default-libmysqlclient-dev python3-venv
```

En Windows, `mysqlclient` suele instalarse desde ruedas precompiladas; si falla, instala las Build Tools de Visual Studio y los conectores de MySQL.

### 5.1.4 Instalar dependencias de Python

```bash
python -m pip install --upgrade pip
pip install -r requirements.txt
```

### 5.1.5 Crear la base de datos y el usuario

El repositorio no incluye un script de creación del usuario MySQL; las credenciales son configurables. Un ejemplo funcional para desarrollo es:

```sql
CREATE DATABASE parklink CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'parklink'@'localhost' IDENTIFIED BY 'CAMBIAR_CLAVE';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, DROP, REFERENCES
  ON parklink.* TO 'parklink'@'localhost';
FLUSH PRIVILEGES;
```

Si usas XAMPP, el usuario por defecto es `root` sin contraseña y el host es `localhost`; eso coincide con los valores por defecto de `app/config/settings.py`.

### 5.1.6 Crear el archivo `.env`

Copia el ejemplo y ajusta los valores:

```bash
cp .env.example .env
```

Contenido mínimo para desarrollo local (sin Docker):

```dotenv
FLASK_APP=wsgi.py
FLASK_DEBUG=1
APP_PORT=5000
SECRET_KEY=cadena-larga-y-aleatoria
JWT_SECRET_KEY=otra-cadena-larga-y-aleatoria
DATABASE_URL=mysql+pymysql://parklink:CAMBIAR_CLAVE@127.0.0.1:3306/parklink?charset=utf8mb4
CORS_ORIGINS=http://localhost:5173,http://127.0.0.1:5173
```

Genera secretos con:

```bash
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

### 5.1.7 Aplicar migraciones y sembrar datos

El archivo `.flaskenv` del repositorio define `FLASK_APP=wsgi.py`, por lo que los comandos `flask` funcionan sin variables adicionales.

```bash
flask db upgrade
python seed.py
```

`seed.py` crea de forma idempotente:

| Usuario | Correo | Contraseña inicial | Rol asignado |
| :--- | :--- | :--- | :--- |
| Administrador Principal | `admin@gmail.com` | `AdminPassword123*` | administrador |
| Vigilante Técnico | `guardia1@gmail.com` | `VigilantePassword123*` | vigilante |

### 5.1.8 Arrancar el servicio en desarrollo

```bash
python run.py
```

La API queda disponible en `http://127.0.0.1:5000` y el chequeo de salud en `http://127.0.0.1:5000/health`.

## 5.2 Aprovisionamiento de la instancia EC2 (staging y producción)

### 5.2.1 Crear la instancia

En AWS Console: **EC2 → Instances → Launch instance**.

| Parámetro | Valor recomendado |
| :--- | :--- |
| Nombre (tag) | `parklink-staging` o `parklink-production` (identificador sugerido; el hostname real lo asigna AWS). |
| AMI | Ubuntu Server 22.04 LTS o 24.04 LTS (64-bit x86). |
| Tipo | `t3.small` (mínimo) o `t3.medium` (recomendado). |
| Key pair | Crear una nueva llave `.pem` y descargarla; se carga como secret `EC2_SSH_KEY`. |
| Almacenamiento | 20–30 GiB gp3. |
| Security Group | SSH 22 desde la IP administrativa o los rangos de GitHub Actions; HTTP 80 público; HTTPS 443 si se configura TLS. **No abrir 3306.** |

### 5.2.2 Conectarse por SSH

```bash
ssh -i "ruta/a/tu-llave.pem" ubuntu@<IP_DE_LA_INSTANCIA>
```

El usuario esperado es `ubuntu`. La primera conexión solicita confirmar la huella del servidor.

### 5.2.3 Ejecutar el script de aprovisionamiento

El repositorio incluye `scripts/setup_ec2_guia03.sh`, idempotente, que instala paquetes, crea `/opt/flaskapp/{app,venv,backups}`, prepara el virtualenv y configura la regla de `sudoers` para las migraciones:

```bash
sudo bash scripts/setup_ec2_guia03.sh
sudo bash scripts/setup_ec2_guia03.sh --check
```

Opciones disponibles: `--base <ruta>`, `--service <nombre>`, `--user <usuario>` y `--check`.

El script **no** crea `/opt/flaskapp/.env` ni la unidad systemd; los verifica y muestra qué falta, porque contienen secretos y valores propios de cada entorno.

### 5.2.4 Instalar MySQL 8.0

Si la instancia no tiene servidor MySQL, instálalo y habilítalo:

```bash
sudo apt update
sudo apt install -y mysql-server mysql-client
sudo systemctl enable --now mysql
sudo mysql_secure_installation
```

Luego crea la base y el usuario del entorno (ejemplo para staging):

```sql
CREATE DATABASE parklink_staging CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'parklink'@'localhost' IDENTIFIED BY 'CAMBIAR_CLAVE';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, DROP, REFERENCES
  ON parklink_staging.* TO 'parklink'@'localhost';
FLUSH PRIVILEGES;
```

## 5.3 Despliegue manual del código en el servidor

### 5.3.1 Ubicar el código en `/opt/flaskapp/app`

```bash
sudo mkdir -p /opt/flaskapp/app
sudo chown -R ubuntu:ubuntu /opt/flaskapp
git clone https://github.com/sara051106garzon-boop/parklink-backend.git /opt/flaskapp/app
```

### 5.3.2 Crear el virtualenv e instalar dependencias

```bash
python3 -m venv /opt/flaskapp/venv
/opt/flaskapp/venv/bin/pip install --upgrade pip
/opt/flaskapp/venv/bin/pip install -r /opt/flaskapp/app/requirements.txt
```

### 5.3.3 Crear `/opt/flaskapp/.env`

```bash
sudo install -m 600 -o ubuntu -g ubuntu /dev/null /opt/flaskapp/.env
nano /opt/flaskapp/.env
```

Contenido de referencia para el esquema systemd:

```dotenv
FLASK_APP=wsgi.py
FLASK_DEBUG=0
APP_PORT=5000
SECRET_KEY=<cadena-aleatoria>
JWT_SECRET_KEY=<cadena-aleatoria>
DATABASE_URL=mysql+pymysql://parklink:CAMBIAR_CLAVE@127.0.0.1:3306/parklink_staging?charset=utf8mb4
MYSQL_HOST=127.0.0.1
MYSQL_PORT=3306
MYSQL_DATABASE=parklink_staging
MYSQL_USER=parklink
MYSQL_PASSWORD=CAMBIAR_CLAVE
CORS_ORIGINS=https://parklink-app.vercel.app,http://localhost:5173
```

El workflow de migraciones lee `MYSQL_*` o, si existe, descompone `DATABASE_URL` para tomar host, puerto, base, usuario y contraseña.

### 5.3.4 Aplicar migraciones y sembrar

```bash
cd /opt/flaskapp/app
/opt/flaskapp/venv/bin/flask --app wsgi db upgrade
/opt/flaskapp/venv/bin/python seed.py
```

### 5.3.5 Crear la unidad systemd

Archivo `/etc/systemd/system/flaskapp.service`:

```ini
[Unit]
Description=ParkLink Flask (Gunicorn)
After=network.target mysql.service

[Service]
User=ubuntu
Group=ubuntu
WorkingDirectory=/opt/flaskapp/app
EnvironmentFile=/opt/flaskapp/.env
ExecStart=/opt/flaskapp/venv/bin/gunicorn --worker-class gthread --threads 8 --workers 1 --bind 127.0.0.1:5000 wsgi:app
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```

Activar el servicio:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now flaskapp
sudo systemctl status flaskapp --no-pager
```

### 5.3.6 Configurar Nginx

Archivo `/etc/nginx/sites-available/flaskapp`:

```nginx
server {
    listen 80 default_server;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
```

Habilitar el sitio:

```bash
sudo ln -sf /etc/nginx/sites-available/flaskapp /etc/nginx/sites-enabled/flaskapp
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

### 5.3.7 Verificar

```bash
sudo -n /usr/bin/systemctl is-active flaskapp
curl -fsS http://localhost/health
```

Respuesta esperada: `{"status":"ok"}`. Si falla, revisar `journalctl -u flaskapp -n 100 --no-pager`.

## 5.4 Alternativa de instalación con Docker Compose

El repositorio incluye `Dockerfile` y `docker-compose.yml` para ejecutar la aplicación y MySQL en contenedores aislados por entorno (`PARKLINK_ENV`).

```bash
cp .env.example .env
# Ajustar PARKLINK_ENV, APP_PORT, DATABASE_URL, DB_USER, DB_PASSWORD, DB_NAME,
# SECRET_KEY, JWT_SECRET_KEY y CORS_ORIGINS.

docker compose config
docker compose up -d --build
docker compose ps

docker compose exec -T web flask --app wsgi db upgrade
docker compose exec -T web python seed.py
```

Consideraciones del esquema Docker:

- El contenedor `web` escucha siempre en `5000`; el host publica `APP_PORT` (`8000` staging, `8001` production).
- El host de `DATABASE_URL` debe ser `db` (servicio interno), nunca `localhost`.
- MySQL no publica el puerto `3306` al host.
- La imagen corre como usuario sin privilegios `appuser` (UID 1000).
- `docker compose down -v` **elimina el volumen y borra la base de datos**; no usarlo en producción.

## 5.5 Recomendaciones de instalación

- No versionar `.env`; el `.gitignore` ya lo excluye.
- Usar permisos `600` para `.env` y `400/600` para la llave `.pem`.
- Fijar una Elastic IP para staging y producción; si la IP cambia, se rompen `EC2_HOST` y el rewrite del frontend.
- Ejecutar `seed.py` una sola vez por base nueva y cambiar las contraseñas iniciales.
- Verificar `/health` después de cada instalación, migración o reinicio.
- Programar respaldos de MySQL y monitorear el espacio en disco.

# 6. Configuración

## 6.1 Variables de entorno

La configuración se centraliza en `app/config/settings.py`. `python-dotenv` carga `.env` con `override=False`, por lo que las variables reales del entorno (systemd, Docker o GitHub Actions) tienen prioridad.

| Variable | Valor / ejemplo | Uso y observaciones |
| :--- | :--- | :--- |
| `PARKLINK_ENV` | `staging` / `production` / `local` | Solo para el esquema Docker: sufijo de proyecto, red, volumen e imagen. |
| `APP_PORT` | `5000` (systemd) / `8000`–`8001` (Docker) | Puerto de escucha. En Docker el contenedor siempre usa 5000 y el host publica `APP_PORT`. |
| `DATABASE_URL` | `mysql+pymysql://usuario:clave@host:3306/base?charset=utf8mb4` | Tiene prioridad sobre las variables `MYSQL_*`. El host debe ser `127.0.0.1` (systemd) o `db` (Docker). |
| `DB_USER` / `DB_PASSWORD` / `DB_NAME` | `parklink` / `<clave>` / `parklink_staging` | Credenciales del contenedor MySQL en Docker; deben coincidir con `DATABASE_URL`. |
| `MYSQL_HOST` / `MYSQL_PORT` / `MYSQL_DATABASE` | `127.0.0.1` / `3306` / `parklink_staging` | Alternativa a `DATABASE_URL` para el esquema local/systemd. |
| `MYSQL_USER` / `MYSQL_PASSWORD` | `parklink` / `<clave>` | Usuario y clave de la aplicación. |
| `SECRET_KEY` | Cadena aleatoria larga | Firma de sesiones de Flask. |
| `JWT_SECRET_KEY` | Cadena aleatoria larga y distinta | Firma de los tokens JWT. |
| `FLASK_DEBUG` | `0` en producción; `1` en local | Activa el modo debug y la recarga automática. |
| `CORS_ORIGINS` | `https://parklink-app.vercel.app,http://localhost:5173` | Orígenes permitidos para HTTP y WebSockets, separados por coma. |
| `MAIL_SERVER` / `MAIL_PORT` | `smtp.gmail.com` / `465` | Servidor SMTP. El código fuerza `MAIL_USE_SSL=True` y `MAIL_USE_TLS=False`. |
| `MAIL_USERNAME` / `MAIL_PASSWORD` | Correo y contraseña de aplicación | Credenciales SMTP (opcionales). |
| `EMAIL_VIGILANTE_DOMINIO` | `guardia1@gmail.com` | Correo exacto o sufijo que asigna el rol `vigilante`. |
| `ADMIN_EMAILS` | `admin@gmail.com` | Lista separada por comas de correos que reciben rol `administrador`. |
| `JWT_ACCESS_TOKEN_EXPIRES` | 8 horas (código) | Definido en `settings.py`, no por variable de entorno. |

## 6.2 Configuración de la aplicación

- **Fábrica de aplicación:** `app/__init__.py` crea la app, registra CORS para `/api/*`, inicializa SQLAlchemy, Bcrypt, JWT, Flask-Mailman, Flask-Migrate y SocketIO, e importa todos los modelos para que Alembic los detecte.
- **Pool de conexiones:** `pool_pre_ping=True`, `pool_recycle=1800`, `pool_size=5`, `max_overflow=10`, `connect_timeout=10`.
- **JWT:** identidad = `id` del usuario; claims adicionales `correo` y `rol`; expiración de 8 horas.
- **Normalización de la URI:** `normalizar_database_url()` convierte `mysql://` y `mysql+mysqldb://` a `mysql+pymysql://`, elimina parámetros no soportados (`ssl-mode`, `charset`) y garantiza `charset=utf8mb4`.
- **Roles por correo:** `AuthService.determinar_rol_por_correo()` asigna `administrador` si el correo está en `ADMIN_EMAILS`, `vigilante` si termina en `EMAIL_VIGILANTE_DOMINIO`, y `usuario` en cualquier otro caso.
- **Validaciones:** correo con expresión regular, contraseña mínima de 8 caracteres y máximo de 72 bytes (límite de bcrypt).
- **Endpoint de salud:** `GET /health` ejecuta `SELECT 1`; responde `{"status":"ok"}` o `{"status":"error"}` con código 500.

## 6.3 Configuración de la base de datos y Alembic

Comandos de Alembic/Flask-Migrate y cuándo usarlos:

| Comando | Cuándo usarlo |
| :--- | :--- |
| `flask db current` | Consultar la revisión aplicada en la base actual. |
| `flask db heads` | Ver la última revisión disponible en el repositorio. |
| `flask db history` | Revisar el historial de migraciones. |
| `flask db upgrade` | Aplicar todas las migraciones pendientes (instalación y despliegue). |
| `flask db upgrade <revision>` | Aplicar hasta una revisión específica (usado por el workflow de migraciones). |
| `flask db downgrade <revision>` | Revertir migraciones (usar con precaución y respaldo previo). |
| `flask db migrate -m "mensaje"` | Generar una migración tras cambiar modelos. Requiere revisión manual. |
| `flask db upgrade --sql` | Ver el SQL que se aplicaría sin ejecutarlo (usado en `dry_run`). |

Cadena de migraciones del repositorio:

1. `802ed3753fc4` — migración inicial limpia (12 tablas, índices y llaves foráneas).
2. `b41f7c9a2e13` — agrega `reservas.celda_id` con llave foránea a `celdas`.
3. `c3d8e5f7a9b1` — agrega campos visuales a `celdas` (`planta`, `estado`, `placa`, `usuario`, `marca`, `modelo`, `color_hex`, `hora_ingreso`).
4. `e15b662e9a82` — crea la tabla aditiva `pruebas_migracion`, usada únicamente para validar de punta a punta el pipeline de migraciones; es inocua para la aplicación.

Verificar privilegios del usuario de base de datos:

```sql
SHOW GRANTS FOR 'parklink'@'localhost';
```

Respaldo y restauración:

```bash
set -a; source /opt/flaskapp/.env; set +a

mysqldump --single-transaction --quick --lock-tables=false \
  -h "${MYSQL_HOST:-127.0.0.1}" -P "${MYSQL_PORT:-3306}" \
  -u "${MYSQL_USER:-parklink}" "${MYSQL_DATABASE:-parklink_staging}" \
  | gzip > "/opt/flaskapp/backups/manual-$(date +%F-%H%M).sql.gz"

gunzip -c /opt/flaskapp/backups/manual-2026-12-09-1200.sql.gz \
  | mysql -h "${MYSQL_HOST:-127.0.0.1}" -P "${MYSQL_PORT:-3306}" \
    -u "${MYSQL_USER:-parklink}" "${MYSQL_DATABASE:-parklink_staging}"
```

La restauración **sobrescribe** los datos existentes; debe hacerse con la aplicación detenida y tras confirmar el respaldo.

## 6.4 Configuración de Git y GitHub

```bash
git remote -v
git status
git checkout -b <rama_DEV>
git add .
git commit -m "descripción del cambio"
git push origin <rama_DEV>
```

El flujo del proyecto usa ramas por integrante y Pull Requests hacia `main`; la suite de pruebas debe pasar antes del merge. Los workflows actuales son:

| Workflow | Archivo | Función |
| :--- | :--- | :--- |
| Pruebas | `.github/workflows/pruebas.yml` | Ejecuta `pytest` en cada push y en Pull Requests hacia `main`, sobre SQLite en memoria. |
| Despliegue | `.github/workflows/despliegue.yml` | Sincroniza `/opt/flaskapp/app` por `rsync`, actualiza dependencias si cambia `requirements.txt`, reinicia `flaskapp` y verifica `/health` local y público. |
| Migraciones | `.github/workflows/migraciones.yml` | Revisa pendientes, aplica guardia expand/contract, respalda, ejecuta `flask db upgrade`, valida `/health` y hace rollback si falla. Se ejecuta manualmente o los domingos 03:00 (Bogotá). |

## 6.5 Configuración de CI/CD (GitHub Actions)

### 6.5.1 Environments y secrets

Crear en GitHub: **Settings → Environments → New environment** con los nombres exactos `staging` y `production`. Cada environment requiere:

| Secret | Obligatorio | Descripción |
| :--- | :--- | :--- |
| `EC2_HOST` | Sí | IP o DNS de la instancia del entorno (`18.227.214.197` staging, `3.138.221.70` production). |
| `EC2_USER` | Sí | Usuario SSH (`ubuntu`). |
| `EC2_SSH_KEY` | Sí | Llave privada completa, con `BEGIN`/`END`. |
| `EC2_KNOWN_HOSTS` | Sí | Salida de `ssh-keyscan -H <EC2_HOST>` (host pinning). |
| `DEPLOY_PATH` | No | Ruta base en la EC2; por defecto `/opt/flaskapp`. |
| `BACKUP_S3_BUCKET` | No | Bucket S3 para respaldos de migraciones. |
| `SLACK_WEBHOOK_URL` | No | Webhook para notificaciones de migración. |

Carga automática en Windows con el helper del repositorio:

```powershell
powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1
powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1 -Entornos staging
powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1 -LimpiarObsoletos
```

Carga manual con GitHub CLI:

```bash
gh secret set EC2_HOST --env staging --body "18.227.214.197"
gh secret set EC2_USER --env staging --body "ubuntu"
gh secret set DEPLOY_PATH --env staging --body "/opt/flaskapp"
ssh-keyscan -H 18.227.214.197 | gh secret set EC2_KNOWN_HOSTS --env staging
Get-Content -Raw "$env:USERPROFILE\.ssh\ec2_github_actions_staging" |
  gh secret set EC2_SSH_KEY --env staging
```

### 6.5.2 Ejecución de workflows

```bash
gh workflow run despliegue.yml -f environment=production --ref main
gh run list --workflow=despliegue.yml --limit 5
gh run watch

gh workflow run migraciones.yml \
  -f environment=staging -f target_revision=head \
  -f dry_run=true -f allow_contract=false --ref main
```

Reglas de despliegue vigentes: `push` a `main` despliega producción; `push` a `staging` despliega staging; `workflow_dispatch` permite elegir el entorno. Si la rama `staging` no existe en el remoto, el disparo por push a esa rama no ocurre hasta crearla.

## 6.6 Configuración de systemd y Nginx

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now flaskapp
sudo systemctl status flaskapp --no-pager
sudo systemctl restart flaskapp
sudo journalctl -u flaskapp -n 100 --no-pager
sudo nginx -t
sudo systemctl reload nginx
```

El script `setup_ec2_guia03.sh` crea `/etc/sudoers.d/flaskapp-migrations` con permiso `NOPASSWD` únicamente para `systemctl stop|start|restart flaskapp` y `cat /opt/flaskapp/.env`. Esto permite que los workflows operen el servicio sin privilegios totales.

## 6.7 Configuración con Docker Compose

```bash
docker compose config
docker compose up -d --build
docker compose ps
docker compose logs --tail=100 web
docker compose exec -T web flask --app wsgi db upgrade
docker compose exec -T web python seed.py
docker compose restart web
```

Variables específicas: `PARKLINK_ENV` (sufijo), `APP_PORT` (puerto host) y `DATABASE_URL` con host `db`. El `docker-compose.yml` espera a que MySQL esté `healthy` y publica únicamente el puerto de la aplicación.

# 7. Diseño de la Arquitectura Física

## 7.1 Ambientes y nombres de equipos

| Ambiente | Nombre lógico / equipo | Ubicación lógica | Dirección IP | Ruta base | Servicio |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Desarrollo | Estación de trabajo del desarrollador | Local (Windows/macOS/Linux) | `127.0.0.1` | Carpeta del repositorio | `python run.py` en `:5000` y MySQL local `:3306` |
| Staging | Instancia EC2 de staging (tag de referencia `parklink-staging`) | AWS EC2, nube pública | `18.227.214.197` | `/opt/flaskapp` | `systemd` + Nginx + MySQL local |
| Producción | Instancia EC2 de producción (tag de referencia `parklink-production`) | AWS EC2, nube pública | `3.138.221.70` | `/opt/flaskapp` | `systemd` + Nginx + MySQL local |
| Frontend | Proyecto en Vercel | Nube Vercel | Dominio `https://parklink-app.vercel.app` | N/A | Rewrite `/api/*` hacia la EC2 de producción |
| CI/CD | Runners de GitHub Actions | Nube GitHub | IP dinámica | N/A | SSH a las EC2 y `rsync` |

Precisiones de fidelidad:

- El **hostname** de cada EC2 lo asigna AWS (por ejemplo, `ip-172-31-xx-xx`); los nombres anteriores son etiquetas lógicas sugeridas, no valores garantizados por el repositorio.
- La **región de AWS** no está fijada en el código ni en los workflows; la define la cuenta o el laboratorio donde se crearon las instancias.
- El repositorio **no define un sitio alterno de procesamiento** (DR). La continuidad se apoya en respaldos de MySQL en `/opt/flaskapp/backups`, la opción de copiarlos a S3 y la reconstrucción de la instancia con este manual.

## 7.2 Direcciones IP y puertos TCP/UDP

| Componente | IP / origen | Puerto | Protocolo | Uso |
| :--- | :--- | :--- | :--- | :--- |
| Administrador / GitHub Actions | IP administrativa o rangos de GitHub | `22` | TCP | SSH, `rsync` y `systemctl` remoto. |
| Navegador / Vercel | Internet | `80` | TCP | HTTP publicado por Nginx. |
| Navegador / Vercel | Internet | `443` | TCP | HTTPS (si se configura TLS en Nginx o ALB). |
| Nginx → Gunicorn | `127.0.0.1` | `5000` | TCP | Proxy inverso local; no debe publicarse. |
| Gunicorn → MySQL | `127.0.0.1` | `3306` | TCP | Conexión SQLAlchemy/PyMySQL; no debe abrirse en el Security Group. |
| Docker Compose (alternativa) | Host EC2 | `8000` / `8001` | TCP | API staging/producción publicada por el contenedor `web`. |
| Docker Compose (alternativa) | Red interna `db` | `3306` | TCP | MySQL interno, sin publicación al host. |
| Frontend local | `127.0.0.1` | `5173` | TCP | Servidor de desarrollo del frontend (origen CORS por defecto). |
| Aplicación → SMTP | Salida a Internet | `465` | TCP | Correo con SSL (opcional). |
| Aplicación → AWS S3 | Salida a Internet | `443` | TCP | Respaldo opcional de migraciones. |

No se identifican puertos UDP requeridos por la aplicación. DNS y NTP usan UDP en el sistema operativo, pero no forman parte de la aplicación.

## 7.3 Dependencias con otros sistemas e interrelaciones

| Dependencia | Tipo | Relación |
| :--- | :--- | :--- |
| GitHub | Obligatoria para CI/CD | Repositorio de código, workflows, secrets y runners. |
| Vercel | Obligatoria para el frontend | Consume `/api/*` mediante rewrite; no accede directo a MySQL. |
| AWS EC2 | Obligatoria | Hospeda staging y producción. |
| MySQL 8.0 | Obligatoria | Persistencia local en cada EC2 o contenedor `db` en Docker. |
| Nginx | Obligatoria en el esquema systemd | Publica 80/443 y hace proxy a Gunicorn. |
| SMTP Gmail | Opcional | Envío de correos de notificación/recuperación. |
| AWS S3 | Opcional | Copia de respaldos de migraciones (`BACKUP_S3_BUCKET`). |
| Slack | Opcional | Notificaciones de resultado de migraciones (`SLACK_WEBHOOK_URL`). |
| Elastic IP | Recomendada | Mantiene estable `EC2_HOST` y el rewrite del frontend. |

Interrelaciones principales:

1. El usuario accede al frontend en Vercel; el navegador llama a `https://parklink-app.vercel.app/api/*`.
2. Vercel reescribe `/api/*` hacia `http://3.138.221.70` (producción) o la IP correspondiente.
3. Nginx recibe la petición en el puerto 80/443 y la reenvía a Gunicorn en `127.0.0.1:5000`.
4. Gunicorn ejecuta la app Flask (`wsgi:app`), que valida JWT y roles.
5. La app consulta MySQL en `127.0.0.1:3306` mediante SQLAlchemy/PyMySQL.
6. GitHub Actions se conecta por SSH (22), sincroniza `/opt/flaskapp/app`, reinicia `flaskapp` y verifica `/health`.
7. El workflow de migraciones detiene `flaskapp`, respalda MySQL, aplica Alembic, arranca el servicio y valida `/health`; si falla, restaura el respaldo.

## 7.4 Diagrama físico

```mermaid
flowchart TB
    subgraph Internet["Internet"]
        U["Usuarios<br/>Administrador / Vigilante / Usuario"]
        V["Frontend Vercel<br/>https://parklink-app.vercel.app"]
        GH["GitHub Actions<br/>runners efímeros"]
    end

    subgraph AWS["AWS (nube pública)"]
        subgraph STG["EC2 Staging · 18.227.214.197 · /opt/flaskapp"]
            N1["Nginx :80/:443"]
            G1["Gunicorn 127.0.0.1:5000"]
            M1[("MySQL 8.0<br/>127.0.0.1:3306")]
        end
        subgraph PRD["EC2 Producción · 3.138.221.70 · /opt/flaskapp"]
            N2["Nginx :80/:443"]
            G2["Gunicorn 127.0.0.1:5000"]
            M2[("MySQL 8.0<br/>127.0.0.1:3306")]
        end
        S3[("S3 opcional<br/>backups")]
    end

    U --> V
    V -->|"HTTPS /api/* rewrite"| N2
    N1 --> G1 --> M1
    N2 --> G2 --> M2
    GH -->|"SSH 22 + rsync"| STG
    GH -->|"SSH 22 + rsync"| PRD
    PRD -.->|"backup .sql.gz"| S3
```

<!-- IMAGEN:arquitectura_fisica.png -->

## 7.5 Esquema por niveles integrado con seguridad

| Nivel | Componentes | Controles de seguridad |
| :--- | :--- | :--- |
| Nivel 1 — Acceso | Usuarios, navegador, Vercel | HTTPS en el frontend; JWT de 8 horas; CORS restringido a orígenes conocidos. |
| Nivel 2 — Perímetro | Security Group de AWS, Nginx | Solo 22 (restringido), 80 y 443 expuestos; MySQL y Gunicorn en `127.0.0.1`; proxy inverso. |
| Nivel 3 — Aplicación | Gunicorn, Flask, blueprints, middlewares | Contraseñas con bcrypt; validación de JWT y rol; usuario de servicio sin privilegios; `FLASK_DEBUG=0`. |
| Nivel 4 — Datos | MySQL 8.0, volumen/backups | Usuario de BD con privilegios mínimos; puerto 3306 no público; respaldos comprimidos y retención de 10. |
| Nivel 5 — Operación | systemd, GitHub Actions, SSH | Llave `.pem` y secrets en GitHub Environments; `sudoers` limitado; host pinning con `EC2_KNOWN_HOSTS`; bitácoras en `journalctl`. |

# 8. Usuarios

## 8.1 Usuarios de base de datos

El repositorio no crea usuarios MySQL automáticamente ni contiene contraseñas reales. El usuario y la base se definen en `.env`/`DATABASE_URL`; el valor de ejemplo del repositorio es `parklink`. Verificación:

```sql
SELECT user, host FROM mysql.user;
SHOW GRANTS FOR 'parklink'@'localhost';
```

| Nombre | Descripción / propósito | Grupos | Privilegios generales a nivel de BD | Privilegios sobre objetos |
| :--- | :--- | :--- | :--- | :--- |
| `parklink` (configurable vía `DB_USER`) | Usuario de la aplicación Flask y de las migraciones Alembic. | No aplica (MySQL no usa grupos de SO). | `USAGE` sobre `*.*`; acceso únicamente a la base del entorno (`parklink_staging`, `parklink_production` o `parklink`). | `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER`, `INDEX`, `DROP`, `REFERENCES` sobre `base.*` (tablas, vistas, índices y llaves foráneas). |
| `root` (administrador MySQL) | Administración del servidor: creación de bases/usuarios, `mysqldump`, restauración y diagnóstico. | No aplica. | Todos los privilegios sobre `*.*`. | Todos los privilegios sobre todos los objetos. **No lo usa la aplicación.** En Docker se genera con `MYSQL_RANDOM_ROOT_PASSWORD=yes`. |

Notas:

- Las migraciones requieren privilegios DDL (`CREATE`, `ALTER`, `INDEX`, `DROP`, `REFERENCES`). Si se separan las responsabilidades, puede crearse un usuario de migración con DDL y un usuario de runtime solo con DML; el repositorio usa uno solo.
- En el esquema Docker, la imagen `mysql:8.0` crea `MYSQL_USER` y le otorga privilegios sobre `MYSQL_DATABASE`; la contraseña proviene de `DB_PASSWORD`.
- El host del usuario suele ser `localhost` para el esquema systemd y `%`/red interna para Docker. Verificarlo con `SHOW GRANTS`.

## 8.2 Usuarios de sistema operativo

| Nombre y dominio/host | Descripción / propósito | Grupos | Privilegios sobre carpetas y servicios |
| :--- | :--- | :--- | :--- |
| `ubuntu` en cada EC2 (hostname asignado por AWS) | Usuario de despliegue y operación; es el `EC2_USER` de los workflows. | `ubuntu`, `sudo`, opcionalmente `docker`. | Dueño de `/opt/flaskapp`, `/opt/flaskapp/app`, `/opt/flaskapp/backups` y del virtualenv; puede reiniciar `flaskapp` sin contraseña vía `/etc/sudoers.d/flaskapp-migrations`; lectura de `/opt/flaskapp/.env`. |
| `root` en cada EC2 | Instalación de paquetes, MySQL, Nginx, systemd y ajustes de seguridad. | `root`. | Control total del sistema. Se usa solo en el aprovisionamiento y en tareas administrativas puntuales. |
| `appuser` (UID 1000) en la imagen Docker | Usuario sin privilegios que ejecuta Gunicorn dentro del contenedor. | `appuser`. | Dueño de `/app`; sin acceso al host ni a privilegios de root. |
| Usuario local del desarrollador (Windows/macOS/Linux) | Ejecuta Python, el venv y las pruebas en su equipo. | Grupo de usuarios del sistema. | Acceso a la carpeta del repositorio y al MySQL local; no requiere privilegios de root salvo para instalar software. |

La regla de `sudoers` creada por `setup_ec2_guia03.sh` es limitada:

```text
ubuntu ALL=(root) NOPASSWD: /usr/bin/systemctl stop flaskapp,
                             /usr/bin/systemctl start flaskapp,
                             /usr/bin/systemctl restart flaskapp,
                             /usr/bin/cat /opt/flaskapp/.env
```

## 8.3 Usuarios de aplicaciones

Los roles están definidos en `RolEnum` (`app/models/usuario.py`): `usuario`, `vigilante` y `administrador`. El rol se guarda como `ENUM` en la tabla `usuarios` y se incluye en el claim `rol` del JWT.

| Nombre / rol | Descripción / propósito | Grupos / roles | Privilegios dentro de la aplicación |
| :--- | :--- | :--- | :--- |
| `administrador` | Gestión completa del parqueadero y del personal. | Rol `administrador`. | Registrar usuarios y vehículos; listar/eliminar vehículos; validar cupo; consultar KPIs y ocupación; gestionar celdas, alertas, configuración, tendencias y logs; exportar reportes Excel/PDF. Varias rutas de `admin.py`, `accesos.py` y `reportes.py` validan explícitamente este rol. |
| `vigilante` | Operación de la portería y los turnos. | Rol `vigilante`. | Apertura/cierre de turno, entradas y salidas, vehículos activos, historial del turno, visitantes, novedades y consulta por placa. Las rutas de `vigilante.py` exigen JWT; la validación explícita de rol no está implementada en todas ellas. |
| `usuario` | Funcionario o conductor con vehículos y reservas propias. | Rol `usuario`. | Panel, perfil, cambio de contraseña, alta de vehículos propios, consulta de reservas e historial, notificaciones y creación de reservas. Las rutas de `usuario.py` exigen JWT; la validación explícita de rol no está implementada en todas ellas. |
| `admin@gmail.com` (seed) | Cuenta administrativa inicial. | `administrador`. | Acceso total según el rol. Cambiar la contraseña tras el primer inicio de sesión. |
| `guardia1@gmail.com` (seed) | Cuenta de vigilancia inicial. | `vigilante`. | Operación de turnos y accesos. Cambiar la contraseña tras el primer inicio de sesión. |

Reglas de asignación y autenticación:

- `ADMIN_EMAILS` (por defecto `admin@gmail.com`) asigna `administrador` si el correo coincide exactamente.
- `EMAIL_VIGILANTE_DOMINIO` (por defecto `guardia1@gmail.com`) asigna `vigilante` si el correo termina en ese valor.
- Cualquier otro correo recibe `usuario`.
- El login devuelve un JWT de 8 horas con `id`, `correo` y `rol`; las rutas protegidas usan `@jwt_required()` y algunas añaden `@rol_requerido(...)` o validaciones internas.
- La cuenta debe estar `activa=True`; de lo contrario el login responde 403.
- El registro de personal se realiza con `POST /api/admin/registrar-usuario` y requiere rol administrador.

Limitación identificada (fidelidad al código): los módulos `vigilante` y `usuario` no aplican un decorador de rol en todas sus rutas; solo exigen un JWT válido. Cualquier usuario autenticado podría invocarlas si conoce la ruta. Se recomienda reforzar `@rol_requerido('vigilante')` y `@rol_requerido('usuario')` según corresponda.

# 9. Contingencias y Soluciones

| Contingencia | Síntoma | Causa probable | Solución recomendada | Prevención |
| :--- | :--- | :--- | :--- | :--- |
| Fallo de migración | El workflow de migraciones falla; `/health` no responde. | Migración incompatible, SQL inválido, esquema desactualizado o BD bloqueada. | El workflow restaura automáticamente el backup `.sql.gz`, arranca `flaskapp` y deja el job en rojo. Revisar `journalctl`, corregir la migración y relanzar con `dry_run=true`. | Probar migraciones en staging, revisar `flask db upgrade --sql` y mantener respaldos. |
| Migración destructiva bloqueada | Error de guardia expand/contract. | La migración contiene `DROP`, `RENAME`, `MODIFY` o `CHANGE` y `allow_contract=false`. | Ejecutar primero la fase expand; aplicar la fase contract en una ventana controlada con `allow_contract=true`. | Separar cambios destructivos en migraciones posteriores. |
| Rollback de backup falla | El job no recupera el servicio. | `mysqldump`/`mysql` ausente, backup corrupto, credenciales incorrectas o disco lleno. | Verificar `mysql-client`, permisos y espacio; restaurar manualmente con `gunzip -c ... | mysql ...`; reiniciar `flaskapp`. | Instalar `mysql-client`, probar restauraciones y monitorear disco. |
| Caída del servicio `flaskapp` | Nginx devuelve 502/504; `/health` falla. | Error de código, dependencia faltante, `.env` inválido o proceso terminado. | `sudo systemctl status flaskapp`, `journalctl -u flaskapp -n 100`, corregir y `sudo systemctl restart flaskapp`. | `Restart=always`, pruebas en CI y verificación de `/health` tras cada despliegue. |
| Error de conexión a MySQL | `Access denied`, `ECONNREFUSED` o `Can't connect`. | MySQL detenido, credenciales o host incorrectos, usuario sin privilegios o puerto cerrado. | `sudo systemctl status mysql`; validar `DATABASE_URL`/`MYSQL_*`; `SHOW GRANTS`; probar `mysql -h 127.0.0.1 -u parklink -p`. | Mantener credenciales en `.env`, no abrir 3306 y verificar tras cada cambio. |
| `/health` responde 500 | `{"status":"error"}`. | `SELECT 1` falla por BD no disponible o configuración incorrecta. | Revisar logs de la app y de MySQL; validar variables; reiniciar el servicio. | Healthcheck en Docker, verificación en workflows y monitoreo. |
| Disco lleno | `No space left on device`; despliegues o backups fallan. | Imágenes Docker, dependencias, logs o respaldos acumulados. | `df -h`, `du -sh /opt/flaskapp/*`, limpiar respaldos antiguos (el workflow conserva 10), `docker system prune` si aplica, ampliar el volumen EBS. | Alarmas de CloudWatch y retención de backups. |
| Espacio de memoria insuficiente | El proceso muere o el sistema se ralentiza. | Instancia demasiado pequeña o MySQL con buffer alto. | Ampliar a `t3.medium`, reducir workers de Gunicorn o ajustar `innodb-buffer-pool-size`. | Dimensionar según la tabla de hardware y monitorear RAM. |
| Fallo de SSH desde GitHub Actions | `Connection timed out` o `Permission denied`. | Security Group sin la IP del runner, llave incompleta o usuario incorrecto. | Revisar `EC2_HOST`, `EC2_USER`, `EC2_SSH_KEY` y `EC2_KNOWN_HOSTS`; permitir el puerto 22 desde los rangos de GitHub o usar SSM/self-hosted runner. | Host pinning, secrets por environment y documentación del rango de IP. |
| IP de la EC2 cambia | El frontend deja de conectarse y el deploy apunta a otra IP. | Se detuvo/inició la instancia sin Elastic IP. | Asociar una Elastic IP, actualizar `EC2_HOST` y el rewrite de Vercel, regenerar `EC2_KNOWN_HOSTS` y redesplegar. | Usar Elastic IP desde el inicio. |
| Error de CORS o login desde Vercel | El frontend carga pero las llamadas fallan. | `CORS_ORIGINS` no incluye el dominio o el rewrite apunta a otra IP/puerto. | Agregar el dominio exacto a `CORS_ORIGINS`, reiniciar `flaskapp`, verificar el rewrite y probar `curl` contra `/api/auth/login`. | Listar solo orígenes reales y probar tras cada despliegue. |
| Token expirado o inválido | Respuestas 401 (`token_expired`, `invalid_token`). | Sesión de más de 8 horas o `JWT_SECRET_KEY` cambió. | Iniciar sesión nuevamente; si se rotó el secreto, todos los tokens previos quedan inválidos. | Comunicar la rotación de secretos y mantener relojes sincronizados. |
| Contraseña rechazada por bcrypt | Error al registrar usuarios. | Contraseña de más de 72 bytes. | Usar una contraseña más corta; el límite es de bcrypt. | Validación ya implementada en `AuthService`. |
| `seed.py` duplicado o credenciales por defecto | Usuarios ya existentes o riesgo de seguridad. | El seed es idempotente y crea cuentas conocidas. | Cambiar las contraseñas iniciales tras el primer login; no volver a ejecutar el seed en bases productivas sin necesidad. | Política de cambio de contraseña y auditoría. |
| Nginx devuelve 502 | El proxy no alcanza Gunicorn. | Servicio detenido, puerto incorrecto o configuración inválida. | `sudo nginx -t`, `systemctl status flaskapp`, `curl http://127.0.0.1:5000/health`; corregir y recargar. | Verificación posterior al despliegue. |
| `docker compose down -v` accidental | Se pierde la base de datos. | El volumen `db_data` se elimina. | Restaurar desde el backup más reciente; reconstruir el entorno. | No usar `-v` en producción y programar respaldos. |
| Workflow sin secrets | Falla en el paso de validación. | Environment incompleto o nombre incorrecto. | Revisar `gh secret list --env <entorno>` y cargar los secrets faltantes. | Usar `cargar-secrets.ps1` y documentar los environments. |
| Rama `staging` inexistente | El push a staging no dispara despliegue. | La rama no existe en el remoto. | Crearla (`git checkout -b staging && git push -u origin staging`) o usar `workflow_dispatch`. | Acordar la estrategia de ramas del equipo. |
| Pruebas fallan y bloquean el despliegue | El job `pytest` queda en rojo. | Regresión de código o entorno de pruebas. | Ejecutar `pytest -v` en local, corregir y volver a subir. | Mantener la suite y revisar el PR antes del merge. |

# 10. Anexo A. Control del documento

| Campo | Valor |
| :--- | :--- |
| Documento | Manual Técnico del Back-End ParkLink |
| Proyecto | ParkLink — Sistema de Gestión de Parqueaderos |
| Repositorio | `https://github.com/sara051106garzon-boop/parklink-backend` |
| Versión | 1.0 |
| Fecha | Diciembre de 2026 |
| Fuentes | Código fuente, `README.md`, `docs/ARQUITECTURA.md`, `docs/API.md`, `migrations/versions/`, `.github/workflows/`, `Dockerfile`, `docker-compose.yml`, `scripts/setup_ec2_guia03.sh`, `.env.example`, `requirements.txt` |
| Elaborado por | Equipo ParkLink |
| Mantenimiento | Actualizar cuando cambien variables de entorno, migraciones, workflows, IPs o rutas de despliegue. |
