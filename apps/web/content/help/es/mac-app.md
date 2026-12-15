La app de D-cubby para Mac lleva tu biblioteca a tu Mac: puedes explorarla y buscar en ella en su propia ventana, verla como una carpeta en Finder, guardar archivos en el Mac y arrastrarlos a Final Cut Pro y otras apps. Viene con la **Edición con licencia** de D-cubby; pídesela a tu administrador.

## Iniciar sesión

1. Abre D-cubby en el Mac. Los servidores de tu red aparecen bajo el formulario de inicio de sesión; haz clic en el tuyo o escribe su dirección.
2. Inicia sesión con tu correo electrónico y tu contraseña de D-cubby.
3. En una red privada, si el Mac aún no confía en el certificado del servidor, haz clic en **Confiar en este servidor…** y compara la huella digital (consulta [Confiar en el certificado de este servidor](/help/trusting-the-server)).
4. macOS te pide activar la carpeta de D-cubby en Finder: **Ajustes del Sistema → General → Ítems de inicio y extensiones (Login Items & Extensions) → Proveedores de archivos (File Providers)**. Solo tú puedes activarla; la app muestra un botón que abre el lugar correcto.

La licencia decide cuántos Mac pueden iniciar sesión. Si todos están en uso, la app muestra tus otros Mac para que puedas cerrar la sesión de uno.

## Tu biblioteca en Finder

Tu biblioteca aparece en la barra lateral de Finder, en **Ubicaciones**. Los archivos se descargan al abrirlos, y macOS elimina las copias descargadas cuando queda poco espacio en el disco. Para conservar un archivo en el Mac, elige **Mantener descargado**; así permanece incluso sin conexión. **Eliminar descarga** vuelve a liberar el espacio.

En **Ajustes → Biblioteca** de la app puedes ver qué está descargado y mover la carpeta a otro disco (debe ser un disco APFS local y cifrado).

## Qué más hace la app

- **Explorar y buscar** sin conexión: la app mantiene un índice de la biblioteca.
- **Subir:** arrastra archivos o carpetas a la ventana, o elige **Subir** (⌘U).
- **Arrastrar hacia fuera:** arrastra archivos a Finder o a Final Cut Pro.
- Las **carpetas inteligentes** y las **zonas de subida** aparecen en la barra lateral; arrastra archivos a una zona de subida para subirlos allí.
- **Eliminados recientemente** es la papelera de la biblioteca.
- **Conectar en Finder** (propietarios y administradores, en **Ajustes → Carpetas del servidor**) monta una carpeta de [entrega por red](/help/network-drops) y crea por sí sola una [contraseña de app](/help/app-passwords) para este Mac.
- **Carpetas vigiladas en este Mac** (propietarios y administradores): los archivos que se colocan en una carpeta del Mac se suben y luego se quitan de ella.

La app mantiene la biblioteca al día en segundo plano, incluso con su ventana cerrada.

## Dispositivos

**Dispositivos** (al final de la barra lateral de la app web, y en los Ajustes de la app para Mac) muestra los Mac con sesión iniciada en tu cuenta. **Revocar** cierra la sesión de uno, por ejemplo la de un Mac que ya no usas.

Al cambiar tu contraseña se cierra la sesión de todos los Mac. El Mac en el que la cambias vuelve a iniciar sesión por sí solo; en los demás, inicia sesión de nuevo.
