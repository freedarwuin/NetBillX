#!/usr/bin/env bash
set -Eeuo pipefail

umask 027

readonly APP_NAME="NetBillX"
readonly APP_REPO="https://github.com/freedarwuin/NetBillX.git"
readonly APP_BRANCH="Development"
readonly WEB_ROOT="/var/www/html"
readonly DB_NAME="NetBillX"
readonly DB_APP_USER="netbillx"
readonly SQL_SCHEMA="/tmp/NetBillX/install/NetBillX.sql"

log() { echo "[NetBillX] $*"; }
die() { echo "[ERROR] $*" >&2; exit 1; }

require_root() {
    if [[ $EUID -eq 0 ]]; then
        die "No ejecute este script como root; ejecútelo con un usuario normal que tenga sudo."
    fi
    command -v sudo >/dev/null || die "sudo no está instalado."
    sudo -v
}

check_os() {
    [[ -r /etc/os-release ]] || die "No se pudo detectar el sistema operativo."
    # shellcheck disable=SC1091
    source /etc/os-release
    if [[ ${ID:-} != "debian" && ${ID_LIKE:-} != *"debian"* ]]; then
        die "Este script requiere Debian o Ubuntu."
    fi
    command -v apt-get >/dev/null || die "apt-get no está disponible."
}

run_package_update() {
    sudo apt-get update
}

install_lamp() {
    log "Actualizando índices de paquetes..."
    run_package_update

    log "Instalando Apache, PHP 8.2+, MariaDB y utilidades..."
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
        apache2 mariadb-server mariadb-client git cron unzip curl rsync \
        php php-cli php-mysql php-curl php-gd php-mbstring php-xml \
        php-zip php-intl php-bcmath composer

    sudo systemctl enable --now apache2
    sudo systemctl enable --now mariadb

    PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.'.'PHP_MINOR_VERSION;')
    PHP_INI="/etc/php/$PHP_VER/apache2/php.ini"
    [[ -f $PHP_INI ]] || die "No se encontró PHP_INI: $PHP_INI"

    sudo sed -Ei 's/^\s*;?max_execution_time\s*=.*/max_execution_time = 3000/' "$PHP_INI"
    sudo sed -Ei 's/^\s*;?post_max_size\s*=.*/post_max_size = 16M/' "$PHP_INI"
    sudo sed -Ei 's/^\s*;?upload_max_filesize\s*=.*/upload_max_filesize = 20M/' "$PHP_INI"
    sudo sed -Ei 's/^\s*;?max_input_time\s*=.*/max_input_time = 1000/' "$PHP_INI"

    sudo phpenmod -v "$PHP_VER" mysqli 2>/dev/null || sudo phpenmod mysqli
    sudo a2enmod rewrite
    sudo systemctl restart apache2

    log "LAMP instalado correctamente."
}

create_database() {
    read -rsp "Ingrese una contraseña para el usuario local de NetBillX: " DB_APP_PASS
    echo
    [[ -n $DB_APP_PASS ]] || die "La contraseña no puede estar vacía."

    sudo mariadb <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_APP_USER}'@'localhost'
  IDENTIFIED BY '${DB_APP_PASS}';
ALTER USER '${DB_APP_USER}'@'localhost'
  IDENTIFIED BY '${DB_APP_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_APP_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

    log "Base de datos y usuario '${DB_APP_USER}' creados."
}

install_netbillx() {
    command -v git >/dev/null || { run_package_update; sudo apt-get install -y git rsync; }

    log "Descargando NetBillX desde la rama ${APP_BRANCH}..."
    sudo rm -rf /tmp/NetBillX
    git clone --depth 1 --branch "$APP_BRANCH" --single-branch "$APP_REPO" /tmp/NetBillX

    [[ -f $SQL_SCHEMA ]] || die "No se encontró el esquema $SQL_SCHEMA"

    if [[ -d $WEB_ROOT && -n $(sudo find "$WEB_ROOT" -mindepth 1 -maxdepth 1 -not -name '.*' -print -quit) ]]; then
        read -rp "El directorio $WEB_ROOT contiene archivos. ¿Desea reemplazarlos? [sí/NO]: " ANSWER
        [[ ${ANSWER,,} == "sí" || ${ANSWER,,} == "si" ]] || die "Instalación cancelada."
    fi

    sudo mkdir -p "$WEB_ROOT"
    sudo rsync -a --delete --exclude='.git' /tmp/NetBillX/ "$WEB_ROOT/"

    sudo cp "$WEB_ROOT/config.sample.php" "$WEB_ROOT/config.php"
    sudo rm -f "$WEB_ROOT/index.html"

    sudo chown -R www-data:www-data "$WEB_ROOT"
    sudo find "$WEB_ROOT" -type d -exec chmod 2755 {} \;
    sudo find "$WEB_ROOT" -type f -exec chmod 0644 {} \;

    log "NetBillX copiado a $WEB_ROOT."
}

configure_database() {
    [[ -f $SQL_SCHEMA ]] || die "Primero debe instalar NetBillX."

    read -rsp "Ingrese la contraseña del usuario local '${DB_APP_USER}': " DB_APP_PASS
    echo
    [[ -n $DB_APP_PASS ]] || die "La contraseña no puede estar vacía."

    mariadb --protocol=socket -u "$DB_APP_USER" -p"$DB_APP_PASS" "$DB_NAME" < "$SQL_SCHEMA"

    cat <<PHP | sudo tee "$WEB_ROOT/config.php" >/dev/null
<?php

\$protocol = (!empty(\$_SERVER['HTTPS']) && \$_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
\$host = \$_SERVER['HTTP_HOST'] ?? \$_SERVER['SERVER_NAME'] ?? 'localhost';
\$baseDir = rtrim(dirname(\$_SERVER['SCRIPT_NAME']), '/\\');
define('APP_URL', \$protocol . \$host . \$baseDir);

\$_app_stage = 'Live';

\$db_host = 'localhost';
\$db_port = '';
\$db_user = '${DB_APP_USER}';
\$db_pass = '${DB_APP_PASS}';
\$db_name = '${DB_NAME}';

error_reporting(E_ERROR);
ini_set('display_errors', 0);
ini_set('display_startup_errors', 0);
PHP

    sudo chown www-data:www-data "$WEB_ROOT/config.php"
    sudo chmod 0640 "$WEB_ROOT/config.php"

    log "Esquema importado y config.php creado."
}

remove_netbillx_cron() {
    local tmp
    tmp=$(mktemp)
    crontab -l 2>/dev/null >"$tmp" || :
    sed '/^# ===== NetBillX Cronjobs =====$/,/^# ===== Fin NetBillX =====$/d' "$tmp" | crontab -
    rm -f "$tmp"
}

configure_cron() {
    [[ -d $WEB_ROOT/system ]] || die "NetBillX no está instalado en $WEB_ROOT."
    command -v php >/dev/null || die "PHP no está instalado."

    remove_netbillx_cron

    local php_path
    php_path=$(command -v php)
    local tmp
    tmp=$(mktemp)

    crontab -l 2>/dev/null >"$tmp" || :
    cat >>"$tmp" <<EOF

# ===== NetBillX Cronjobs =====
*/5 * * * * cd $WEB_ROOT/system/ && $php_path -f cron.php >/dev/null 2>&1
0 7 * * * cd $WEB_ROOT/system/ && $php_path -f cron_reminder.php >/dev/null 2>&1
# ===== Fin NetBillX =====
EOF

    crontab "$tmp"
    rm -f "$tmp"

    log "Cron de NetBillX configurado para el usuario $(whoami)."
    crontab -l
}

install_complete() {
    install_lamp
    install_netbillx
    create_database
    configure_database
    configure_cron

    log "Instalación completa finalizada."
    log "Abra http://IP_DEL_SERVIDOR/install/ para finalizar si el instalador web lo solicita."
}

uninstall_netbillx() {
    read -rp "Esta acción eliminará NetBillX, su base de datos y paquetes relacionados. ¿Continuar? [sí/NO]: " ANSWER
    [[ ${ANSWER,,} == "sí" || ${ANSWER,,} == "si" ]] || { log "Operación cancelada."; return; }

    sudo mariadb -e "DROP DATABASE IF EXISTS \`${DB_NAME}\`; DROP USER IF EXISTS '${DB_APP_USER}'@'localhost'; FLUSH PRIVILEGES;" 2>/dev/null || true
    remove_netbillx_cron

    sudo rm -rf "$WEB_ROOT"
    sudo mkdir -p "$WEB_ROOT"
    sudo chown www-data:www-data "$WEB_ROOT"

    log "NetBillX fue desinstalado."
}

main_menu() {
    while true; do
        cat <<'MENU'

===== MENÚ DE INSTALACIÓN =====
1) Instalar LAMP, PHP y MariaDB
2) Instalar NetBillX
3) Crear base de datos y usuario de aplicación
4) Importar esquema y configurar config.php
5) Configurar cron de NetBillX
6) Instalación completa
7) Eliminar cron de NetBillX
8) Desinstalar NetBillX
9) Salir
MENU
        read -rp "Seleccione una opción: " option
        case "$option" in
            1) install_lamp ;;
            2) install_netbillx ;;
            3) create_database ;;
            4) configure_database ;;
            5) configure_cron ;;
            6) install_complete ;;
            7) remove_netbillx_cron; log "Cron eliminado." ;;
            8) uninstall_netbillx ;;
            9) exit 0 ;;
            *) log "Opción inválida." ;;
        esac
    done
}

require_root
check_os
main_menu
