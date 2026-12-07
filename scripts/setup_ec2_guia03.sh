#!/usr/bin/env bash
# =============================================================================
# setup_ec2_guia03.sh — Aprovisionamiento idempotente de la EC2 para ParkLink
# =============================================================================
# Prepara una instancia Ubuntu para los workflows "Deploy App" y
# "03 - Scheduled Migrations" (Guía 03 / systemd):
#
#   1. Instala mysql-client, curl, gzip, rsync, python3-venv, pip y las
#      librerías de desarrollo de MySQL (pkg-config, default-libmysqlclient-dev).
#   2. Crea ${BASE}/{app,venv,backups} con dueño del usuario de despliegue.
#   3. Crea el venv si no existe.
#   4. Configura /etc/sudoers.d/flaskapp-migrations con NOPASSWD para:
#        systemctl stop|start|restart <servicio>
#        cat ${BASE}/.env
#   5. Verifica que existan ${BASE}/.env y la unidad systemd <servicio>.
#
# Uso (en la EC2, como el usuario de despliegue, normalmente "ubuntu"):
#
#   sudo bash scripts/setup_ec2_guia03.sh
#   sudo bash scripts/setup_ec2_guia03.sh --base /opt/flaskapp --service flaskapp
#   sudo bash scripts/setup_ec2_guia03.sh --check      # solo verifica, no instala
#
# El script es idempotente: se puede ejecutar varias veces sin efectos dobles.
# NO crea ${BASE}/.env ni la unidad systemd: esos dos elementos son secretos /
# específicos del entorno y deben existir según la Guía 03. El script los
# verifica y, si faltan, muestra exactamente qué crear.
# =============================================================================
set -euo pipefail

BASE="/opt/flaskapp"
SERVICE="flaskapp"
DEPLOY_USER="${SUDO_USER:-$USER}"
CHECK_ONLY=0

usage() {
  cat <<'EOF'
Uso: sudo bash scripts/setup_ec2_guia03.sh [opciones]

  --base <ruta>       Ruta base en la EC2 (default: /opt/flaskapp)
  --service <nombre>  Nombre de la unidad systemd (default: flaskapp)
  --user <usuario>    Usuario dueño y de despliegue (default: SUDO_USER/$USER)
  --check             Solo verifica requisitos; no instala ni modifica nada
  -h, --help          Muestra esta ayuda
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)    BASE="${2:?falta valor para --base}"; shift 2 ;;
    --service) SERVICE="${2:?falta valor para --service}"; shift 2 ;;
    --user)    DEPLOY_USER="${2:?falta valor para --user}"; shift 2 ;;
    --check)   CHECK_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  echo "ERROR: ejecuta este script con sudo: sudo bash $0 ..." >&2
  exit 1
fi

if ! id "$DEPLOY_USER" >/dev/null 2>&1; then
  echo "ERROR: el usuario '$DEPLOY_USER' no existe." >&2
  exit 1
fi

SYSTEMCTL="$(command -v systemctl || true)"
if [[ -z "$SYSTEMCTL" ]]; then
  echo "ERROR: systemctl no está disponible; ¿es una instancia con systemd?" >&2
  exit 1
fi

log()  { printf '\n=== %s ===\n' "$*"; }
ok()   { printf '  [OK] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*" >&2; }

# -----------------------------------------------------------------------------
# 1. Paquetes del sistema
# -----------------------------------------------------------------------------
install_packages() {
  log "1/5 Paquetes del sistema"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  # mysql-client puede no existir como paquete en algunas versiones de Ubuntu.
  # pkg-config + default-libmysqlclient-dev son necesarios para compilar
  # mysqlclient durante `pip install -r requirements.txt` en el deploy.
  apt-get install -y mysql-client curl gzip rsync python3 python3-venv python3-pip \
    build-essential pkg-config default-libmysqlclient-dev \
    || apt-get install -y default-mysql-client curl gzip rsync python3 python3-venv python3-pip \
      build-essential pkg-config libmysqlclient-dev
  ok "mysql-client, curl, gzip, rsync, python3-venv, pip y libs de mysqlclient instalados"
}

# -----------------------------------------------------------------------------
# 2. Directorios y permisos
# -----------------------------------------------------------------------------
create_dirs() {
  log "2/5 Directorios y permisos"
  install -d -m 0755 -o "$DEPLOY_USER" -g "$DEPLOY_USER" \
    "$BASE" "$BASE/app" "$BASE/backups"
  chown -R "$DEPLOY_USER:$DEPLOY_USER" "$BASE/app" "$BASE/backups"
  ok "$BASE/app y $BASE/backups pertenecen a $DEPLOY_USER:$DEPLOY_USER"
}

# -----------------------------------------------------------------------------
# 3. Virtualenv
# -----------------------------------------------------------------------------
create_venv() {
  log "3/5 Virtualenv"
  if [[ -x "$BASE/venv/bin/python" && -x "$BASE/venv/bin/pip" ]]; then
    ok "El venv ya existe: $BASE/venv"
  else
    sudo -u "$DEPLOY_USER" python3 -m venv "$BASE/venv"
    ok "Venv creado: $BASE/venv"
  fi
  chown -R "$DEPLOY_USER:$DEPLOY_USER" "$BASE/venv"
  sudo -u "$DEPLOY_USER" "$BASE/venv/bin/pip" install --upgrade pip setuptools wheel >/dev/null
  ok "pip/setuptools/wheel actualizados"
}

# -----------------------------------------------------------------------------
# 4. sudoers sin contraseña para los comandos que usan los workflows
# -----------------------------------------------------------------------------
configure_sudoers() {
  log "4/5 sudoers para migraciones/despliegue"
  local file="/etc/sudoers.d/flaskapp-migrations"
  local tmp
  tmp="$(mktemp)"

  cat > "$tmp" <<EOF
# Generado por scripts/setup_ec2_guia03.sh
# Permite a $DEPLOY_USER operar el servicio $SERVICE sin contraseña.
$DEPLOY_USER ALL=(root) NOPASSWD: $SYSTEMCTL stop $SERVICE, $SYSTEMCTL start $SERVICE, $SYSTEMCTL restart $SERVICE, /usr/bin/cat $BASE/.env
EOF

  if ! visudo -cf "$tmp" >/dev/null; then
    rm -f "$tmp"
    echo "ERROR: la regla de sudoers no es válida." >&2
    exit 1
  fi

  install -m 0440 -o root -g root "$tmp" "$file"
  rm -f "$tmp"

  if sudo -u "$DEPLOY_USER" sudo -n "$SYSTEMCTL" is-active --quiet "$SERVICE" 2>/dev/null; then
    ok "Regla instalada y verificada: $file"
  else
    # is-active devuelve != 0 si el servicio está inactivo; no es un error de sudo.
    if sudo -u "$DEPLOY_USER" sudo -n -l "$SYSTEMCTL" start "$SERVICE" >/dev/null 2>&1; then
      ok "Regla instalada: $file"
    else
      warn "La regla se instaló, pero no se pudo verificar con 'sudo -n -l'."
    fi
  fi
}

# -----------------------------------------------------------------------------
# 5. Verificación de .env y unidad systemd
# -----------------------------------------------------------------------------
verify() {
  log "5/5 Verificación"
  local missing=0

  if [[ -f "$BASE/.env" ]]; then
    ok "Existe $BASE/.env"
    if [[ "$(stat -c '%a' "$BASE/.env")" != "600" ]]; then
      warn "Se recomienda: sudo chmod 600 $BASE/.env"
    fi
  else
    warn "FALTA $BASE/.env (créalo con las variables de la Guía 03)."
    missing=1
  fi

  if "$SYSTEMCTL" cat "$SERVICE" >/dev/null 2>&1; then
    ok "Existe la unidad systemd $SERVICE"
    if "$SYSTEMCTL" is-enabled --quiet "$SERVICE"; then
      ok "La unidad $SERVICE está habilitada"
    else
      warn "La unidad $SERVICE no está habilitada: sudo systemctl enable $SERVICE"
    fi
  else
    warn "FALTA la unidad systemd $SERVICE (/etc/systemd/system/$SERVICE.service)."
    missing=1
  fi

  if command -v nginx >/dev/null 2>&1; then
    ok "Nginx instalado"
  else
    warn "Nginx no está instalado: el health check http://localhost/health requiere Nginx (Guía 03)."
    missing=1
  fi

  if [[ $missing -ne 0 ]]; then
    cat >&2 <<EOF

Quedan pasos manuales antes de lanzar el deploy:
  1. Crear $BASE/.env con las variables reales del entorno (permisos 600).
  2. Crear /etc/systemd/system/$SERVICE.service (ver README, sección Guía 03).
  3. Instalar y configurar Nginx para proxear /health y /api hacia la app.
  4. sudo systemctl daemon-reload && sudo systemctl enable --now $SERVICE

Cuando 1-4 estén listos, vuelve a ejecutar:
  sudo bash scripts/setup_ec2_guia03.sh --check
EOF
    return 1
  fi

  ok "Todo listo para desplegar y migrar"
}

if [[ $CHECK_ONLY -eq 1 ]]; then
  verify
  exit $?
fi

install_packages
create_dirs
create_venv
configure_sudoers
verify
