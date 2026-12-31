Una copia de seguridad es una copia de todo lo que D-cubby necesita para recuperarse tras el fallo de un disco o la pérdida de un servidor. El administrador del servidor configura las copias en el servidor, y luego los propietarios y administradores las programan y supervisan desde **Configuración → Copias de seguridad**.

## Qué contiene una copia

- **La base de datos:** los detalles de cada archivo, las etiquetas, las carpetas inteligentes, los usuarios, los grupos y la configuración hecha en la app.
- **Los archivos almacenados:** los originales de todo lo que hay en la biblioteca.
- **La configuración del servidor** (contraseñas, claves, la licencia y la autoridad de certificación), **cifrada** con la frase de contraseña de la copia.

Las copias se guardan en una carpeta del servidor, idealmente en un segundo disco, una unidad USB o un recurso de red (NAS), para que el fallo de un solo disco no se lleve ambas cosas. Después de la primera copia, cada una copia solo los archivos nuevos, así que las siguientes son rápidas.

## Configurar las copias (en el servidor)

```
dcubby backup setup
```

Esto pide la carpeta de copias y la **frase de contraseña de la copia**. Después, para guardar también una copia en otro lugar (un bucket compatible con S3, como AWS S3, Cloudflare R2, Backblaze B2 o Wasabi):

```
dcubby backup offsite
```

Una copia en el servidor no sobrevive a un incendio, una inundación o un robo; la copia externa sí.

## La frase de contraseña de la copia

La configuración de cada copia se cifra con la frase de contraseña elegida al configurarlas. **Guárdala en un lugar seguro, lejos del servidor**, en un gestor de contraseñas o en papel. Si se pierde, nadie puede abrir la configuración de tus copias, y no hay forma de restablecerla. La biblioteca en sí (base de datos y archivos) aún se podría restaurar, pero habría que volver a configurar el servidor.

La base de datos y los archivos de una copia no están cifrados, así que mantén privadas la carpeta de copias y el bucket.

## Programación e historial (en la app)

En **Configuración → Copias de seguridad**:

- **Hacer copia ahora** inicia una copia.
- **Programación:** haz copias automáticamente una vez al día a la hora que elijas, y elige cuántas copias conservar. Las más antiguas se eliminan después de cada copia, tanto en la carpeta como en la copia externa.
- **Estado** muestra la última y la próxima copia, y la copia externa.
- **Historial** muestra las copias recientes, incluidas las fallidas, con lo que copió cada una. Si un archivo ya no coincide con su suma de verificación, se indica ahí.

## Restaurar

La restauración se hace en el servidor, que pregunta antes de cambiar nada:

- `dcubby backup list` muestra las copias (`--offsite` para las del bucket).
- `dcubby restore` recupera la más reciente, o `dcubby restore BACKUP` una concreta. Añade `--offsite` para descargarla antes desde el bucket.
- En un servidor nuevo, añade `--with-settings` para restaurar también la configuración del servidor; pide la frase de contraseña de la copia.
- Para mover la biblioteca a otro almacenamiento (del disco del servidor a un bucket, de vuelta, o a otro bucket o proveedor), configura primero el almacenamiento nuevo y luego añade `--migrate-storage`. Los archivos se copian allí desde la copia de seguridad; el almacenamiento anterior no se vacía.
