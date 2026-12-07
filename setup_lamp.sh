#!/bin/bash
set -e

# ===== Funciones =====

# Instalar LAMP + MariaDB + phpMyAdmin
instalar_lamp() {
    echo "Actualizando sistema..."
    sudo apt update && sudo apt upgrade -y

    echo "Instalando utilidades necesarias..."
    sudo apt install git -y

    echo "Instalando Apache2..."
    sudo apt install apache2 -y

    echo "Instalando PHP y módulo MySQL..."
    sudo apt install php php-mysql -y

    sudo systemctl restart apache2

    echo "Instalando MariaDB..."
    sudo apt install mariadb-server mariadb-client -y

    echo "Configurando MariaDB automáticamente..."
    sudo mariadb -e "DELETE FROM mysql.user WHERE User='';"
    sudo mariadb -e "DROP DATABASE IF EXISTS test;"
    sudo mariadb -e "DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';"
    sudo mariadb -e "FLUSH PRIVILEGES;"

    echo "Habilitando conexiones remotas en MariaDB..."
    sudo sed -i 's/^bind-address.*/bind-address = 0.0.0.0/' /etc/mysql/mariadb.conf.d/50-server.cnf
    sudo systemctl restart mariadb

    echo "Instalando phpMyAdmin..."
    sudo apt install phpmyadmin -y

    sudo phpenmod mysqli

    PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')
    PHP_INI="/etc/php/$PHP_VER/apache2/php.ini"

    sudo sed -i 's/^max_execution_time = .*/max_execution_time = 3000/' $PHP_INI
    sudo sed -i 's/^post_max_size = .*/post_max_size = 16M/' $PHP_INI
    sudo sed -i 's/^upload_max_filesize = .*/upload_max_filesize = 20M/' $PHP_INI
    sudo sed -i 's/^max_input_time = .*/max_input_time = 1000/' $PHP_INI

    sudo systemctl restart apache2

    echo "LAMP + phpMyAdmin instalados correctamente."
}

# Crear usuario remoto en MariaDB
crear_usuario_mariadb() {
    read -p "Ingrese nombre de usuario MariaDB a crear: " DB_USER
    read -sp "Ingrese contraseña para usuario $DB_USER: " DB_PASS
    echo
    sudo mariadb -e "CREATE USER '$DB_USER'@'%' IDENTIFIED BY '$DB_PASS';"
    sudo mariadb -e "GRANT ALL PRIVILEGES ON *.* TO '$DB_USER'@'%' WITH GRANT OPTION;"
    sudo mariadb -e "FLUSH PRIVILEGES;"
    echo "Usuario $DB_USER creado con acceso remoto."
}

# Habilitar root remoto
habilitar_root_remoto() {
    read -sp "Ingrese nueva contraseña para root remoto: " ROOT_PASS
    echo

    sudo mariadb <<EOF
ALTER USER 'root'@'localhost' IDENTIFIED VIA mysql_native_password USING PASSWORD('$ROOT_PASS');
CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED BY '$ROOT_PASS';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
EOF

    echo "Acceso remoto root habilitado."
}

# Instalar NetBillX
instalar_netbillx() {

    if ! command -v git &> /dev/null; then
        sudo apt update
        sudo apt install git -y
    fi

    echo "Instalando NetBillX..."
    sudo rm -f /var/www/html/index.html
    git clone https://github.com/freedarwuin/NetBillX.git

    sudo mv NetBillX/* /var/www/html/
    sudo rm -rf NetBillX/
    sudo rm -f /var/www/html/config.sample.php

    sudo chown -R www-data:www-data /var/www/html
    sudo find /var/www/html -type d -exec chmod 755 {} \;
    sudo find /var/www/html -type f -exec chmod 644 {} \;

    echo "NetBillX instalado."
}

# Configurar / Actualizar cron NetBillX
configurar_cron_netbillx() {

    if [ ! -d "/var/www/html/system" ]; then
        echo "NetBillX no está instalado."
        return 1
    fi

    PHP_PATH=$(which php)

    JOBS=$(cat <<EOF

# ===== NetBillX Cronjobs =====
*/5 * * * * cd /var/www/html/system/ && /usr/bin/php -f cron.php
0 7 * * * cd /var/www/html/system/ && /usr/bin/php -f cron_reminder.php

# ===== BCV =====
# Ejecuta BCV a las 6:00 PM lunes a viernes
59 17 * * 1-5 cd /var/www/html/system/ && /usr/bin/php -f cron_bcv.php

# Enviar mensaje 5 minutos después (6:05 PM)
0 18 * * 1-5 cd /var/www/html/MONITOR/ && /usr/bin/php -f send_bcv.php

# ===== Fin NetBillX =====
EOF
)

    (
        crontab -l 2>/dev/null | \
        sed '/# ===== NetBillX Cronjobs =====/,/# ===== Fin NetBillX =====/d'
        echo "$JOBS"
    ) | crontab -

    echo "Cron NetBillX configurado correctamente."
    crontab -l
}

# Eliminar SOLO cron NetBillX
eliminar_cron_netbillx() {

    if ! crontab -l &>/dev/null; then
        echo "No existe crontab."
        return 0
    fi

    crontab -l 2>/dev/null | \
    sed '/# ===== NetBillX Cronjobs =====/,/# ===== Fin NetBillX =====/d' | \
    crontab -

    echo "Cron NetBillX eliminado."
    crontab -l
}

# Crear BD NetBillX
crear_bd_netbillx() {
    read -sp "Ingrese contraseña root MariaDB: " ROOT_PASS
    echo
    mariadb -u root -p"$ROOT_PASS" -e "CREATE DATABASE IF NOT EXISTS NetBillX;"
    echo "Base de datos creada."
}

# Instalación completa
instalacion_completa() {
    instalar_lamp
    crear_usuario_mariadb
    instalar_netbillx
    crear_bd_netbillx
    configurar_cron_netbillx
    echo "Instalación completa finalizada."
}

# Desinstalar todo
desinstalar_todo() {
    read -sp "Ingrese contraseña root MariaDB: " ROOT_PASS
    echo

    mysql -u root -p"$ROOT_PASS" -e "DROP DATABASE IF EXISTS NetBillX;"
    mysql -u root -p"$ROOT_PASS" -e "FLUSH PRIVILEGES;"

    sudo rm -rf /var/www/html/*

    sudo apt remove --purge -y apache2 mariadb-server mariadb-client php php-mysql phpmyadmin git
    sudo apt autoremove -y
    sudo apt autoclean -y

    eliminar_cron_netbillx

    echo "Sistema eliminado completamente."
}

# ===== Menú =====
while true; do
    echo "===== MENU DE INSTALACION ====="
    echo "1) Instalar LAMP + MariaDB + phpMyAdmin"
    echo "2) Crear usuario remoto en MariaDB"
    echo "3) Habilitar acceso remoto root"
    echo "4) Instalar NetBillX"
    echo "5) Crear base de datos NetBillX"
    echo "6) Instalación completa automática"
    echo "7) Configurar / Actualizar Cron NetBillX"
    echo "8) Eliminar SOLO Cron NetBillX"
    echo "9) Eliminar BD NetBillX y desinstalar todo"
    echo "10) Salir"

    read -p "Seleccione una opción: " opcion

    case $opcion in
        1) instalar_lamp ;;
        2) crear_usuario_mariadb ;;
        3) habilitar_root_remoto ;;
        4) instalar_netbillx ;;
        5) crear_bd_netbillx ;;
        6) instalacion_completa ;;
        7) configurar_cron_netbillx ;;
        8) eliminar_cron_netbillx ;;
        9) desinstalar_todo ;;
        10) exit 0 ;;
        *) echo "Opción inválida." ;;
    esac
done
