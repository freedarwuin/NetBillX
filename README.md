# NetBillX

![NetBillX](install/img/logo.png)

**Plataforma de facturación y gestión ISP para infraestructura MikroTik**, con soporte para Hotspot, PPPoE, FreeRADIUS, cupones de acceso y múltiples routers.

[![PHP](https://img.shields.io/badge/PHP-8.2%2B-777BB4?logo=php&logoColor=white)](https://www.php.net/)
[![MikroTik](https://img.shields.io/badge/MikroTik-Hotspot%20%2F%20PPPoE-2d2d2d)](https://mikrotik.com/)
[![License](https://img.shields.io/badge/Licencia-GPLv2-blue.svg)](LICENSE)
[![Discussions](https://img.shields.io/badge/Soporte-Discussions-green.svg)](https://github.com/freedarwuin/NetBillX/discussions)

## Acerca del proyecto

NetBillX centraliza la administración de usuarios, planes, facturación y cobros de proveedores de servicios de Internet que utilizan dispositivos MikroTik. Permite automatizar la venta y renovación de servicios, gestionar cupones Hotspot y sincronizar clientes y planes con uno o varios routers.

## Funcionalidades principales

- Generación e impresión de vouchers y cupones Hotspot
- Administración de usuarios, planes y servicios
- Gestión de clientes con saldo y renovación automática
- Soporte para MikroTik Hotspot y PPPoE
- Administración de múltiples routers MikroTik
- Integración con FreeRADIUS y base de datos
- Auto-registro de clientes
- Pasarelas de pago mediante plugins
- Plugins extensibles desde el Administrador de Plugins
- Inicio de sesión con validación SMS
- Notificaciones por WhatsApp y Telegram
- Temas personalizables e interfaz adaptable
- Soporte multi idioma
- Actualización de componentes y generación de reportes
- Ejecución posible en servidores Linux, Windows y Raspberry Pi

## Requisitos

### Instalación estándar

- PHP 8.2 o superior
- MySQL 8.0 recomendado
- Extensiones PHP:
  - PDO
  - MySQLi
  - GD2
  - cURL
  - ZIP
  - Mbstring
- Servidor web Apache o compatible
- Acceso desde PHP al servidor de base de datos
- Conexión a los routers MikroTik que se administrarán

Para producción se recomienda Linux y Apache, PHP-FPM o Litespeed, junto con un usuario de sistema con permisos limitados y una base de datos separada.

### Instalación con Docker

Se incluye una configuración de ejemplo basada en Apache y MySQL 8.0:

```bash
cp docker-compose.example.yml docker-compose.yml
docker compose up -d --build
```

La aplicación quedará disponible en `http://localhost` y MySQL en el puerto `3306`.

> **Importante:** antes de usar Docker en producción, cambia las contraseñas de ejemplo, configura volúmenes persistentes y protege la exposición del puerto MySQL.

> Nota: el `Dockerfile` actual utiliza PHP 7.4, mientras que NetBillX recomienda PHP 8.2 o superior. Se recomienda actualizar la imagen de PHP antes de desplegar en producción.

## Instalación rápida

1. Clona o descarga el repositorio.
2. Configura un virtual host o carpeta pública en Apache.
3. Crea una base de datos MySQL.
4. Copia y completa el archivo de configuración:

   ```bash
   cp config.sample.php config.php
   ```

5. Abre la aplicación en el navegador y sigue el asistente de instalación disponible en `/install`.
6. Configura los datos de acceso a la base de datos y una cuenta administrativa.
7. Añade los routers MikroTik desde el panel de administración.

La guía completa está disponible en la [Wiki de NetBillX](https://github.com/freedarwuin/NetBillX/wiki).

## Configuración de base de datos

El archivo `config.sample.php` contiene la estructura base de conexión:

```php
$db_host = "localhost";
$db_port = "";
$db_user = "root";
$db_pass = "";
$db_name = "NetBillX";
```

Configura estos valores según tu entorno y conserva `config.php` fuera del control de cambios si contiene credenciales privadas.

## Pasarelas de pago y plugins

Las extensiones se administran desde el panel de NetBillX:

- [Pasarelas de pago](https://github.com/orgs/freedarwuin/repositories?q=payment+gateway)
- [Plugins](https://github.com/orgs/freedarwuin/repositories?q=plugin)

Las pasarelas y plugins pueden descargarse e instalarse directamente desde el Administrador de Plugins del sistema.

## Integración con FreeRADIUS

NetBillX incluye soporte para autenticación y administración mediante una base de datos FreeRADIUS.

Consulta la documentación de [FreeRADIUS](https://github.com/freedarwuin/NetBillX/wiki/FreeRadius) para conocer la estructura requerida y los pasos de integración.

## Actualizaciones y versión

La versión actual se declara en [`version.json`](version.json).

Antes de actualizar:

1. Realiza una copia de seguridad de la base de datos.
2. Guarda una copia del directorio de instalación.
3. Conserva los cambios personalizados dentro de `ui/ui_custom`.
4. Revisa el [`CHANGELOG.md`](CHANGELOG.md).

## Desarrollo

El proyecto utiliza Smarty, JavaScript, CSS y componentes PHP. Las dependencias PHP del sistema están declaradas en [`system/composer.json`](system/composer.json).

Para modificar temas:

- Los temas se encuentran en `ui/themes`.
- Los nombres de carpetas deben contener únicamente caracteres alfanuméricos y guiones bajos.
- Los diseños personalizados deben colocarse en `ui/ui_custom` para evitar que sean reemplazados durante una actualización.

## Comunidad y soporte

- [Discusiones en GitHub](https://github.com/freedarwuin/NetBillX/discussions)
- [Wiki y documentación](https://github.com/freedarwuin/NetBillX/wiki)
- [Telegram](https://t.me/freedarwuin)
- [WhatsApp](https://wa.me/584224512433)

Las preguntas generales pueden plantearse en las discusiones sin costo. El soporte técnico personalizado es un servicio independiente.

## Licencia

NetBillX se distribuye bajo la **GNU General Public License v2.0**. Consulta el archivo [`LICENSE`](LICENSE) para conocer los términos completos.

## Contribuir

Las contribuciones son bienvenidas:

1. Haz un fork del repositorio.
2. Crea una rama para tu cambio.
3. Mantén los cambios enfocados y documentados.
4. Envía un Pull Request con una descripción clara y los casos de prueba pertinentes.

## Donaciones

[![Donate con PayPal](https://img.shields.io/badge/Donate-PayPal-green.svg)](https://paypal.me/DPedroa)

## Agradecimientos

Agradecemos a los proveedores de Internet, patrocinadores y colaboradores que apoyan el desarrollo y la mejora continua de NetBillX.

<a href="https://github.com/freedarwuin/NetBillX/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=freedarwuin/NetBillX" alt="Contribuidores de NetBillX" />
</a>
