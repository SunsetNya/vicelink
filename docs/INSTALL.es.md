# Instalar ViceLink

ViceLink no está en la App Store. Se instala desde un ordenador, con el archivo `.ipa` de [Releases](https://github.com/SunsetNya/vicelink/releases/latest) y tu propio Apple ID. No hace falta jailbreak.

## Lo que necesitas

| | |
|---|---|
| **iPhone** | Con **iOS 26.1 o posterior** (iPhone 11 en adelante). No está pensada para iPad ni Android |
| **Espacio** | Unos 200 MB: el mapa entero va dentro |
| **Ordenador** | Windows o macOS, con cable USB la primera vez |
| **Apple ID** | Vale uno gratuito. Es mejor usar uno secundario |

## La primera vez

1. Instala [Sideloadly](https://sideloadly.io). En Windows necesita también iTunes, y iCloud si lo pide: usa las versiones de la web de Apple, no las de Microsoft Store.
2. Descarga `ViceLink-x.y.z.ipa` de [la última versión](https://github.com/SunsetNya/vicelink/releases/latest).
3. Conecta el iPhone por USB, desbloquéalo y pulsa **Confiar**.
4. Abre Sideloadly y arrastra el `.ipa` al recuadro grande. Elige tu iPhone y escribe tu Apple ID.
5. En **Advanced options**, no marques «Remove app extensions» (quitaría la pantalla de bloqueo) y no cambies el Bundle ID.
6. Pulsa **Start**. Te pedirá la contraseña y el código de verificación de Apple.
7. En el iPhone: **Ajustes → General → VPN y gestión de dispositivos → tu Apple ID → Confiar**.
8. En **Ajustes → Privacidad y seguridad → Modo de desarrollador**, actívalo y reinicia. Esta opción aparece después de la primera instalación.

## Actualizar o renovar

- **Para actualizar**, repite los pasos 2 a 6 con el `.ipa` nuevo y **el mismo Apple ID**. Se instala encima y conserva tu progreso.
- **La firma de un Apple ID gratuito dura 7 días.** Sideloadly puede renovarla solo si el ordenador está encendido y ve el iPhone por USB o por la misma wifi. Si caduca, la app deja de abrirse pero no pierde nada: vuelve a instalarla encima.
- **No borres la app para actualizarla:** se borraría tu progreso. Para tener una copia aparte: Ajustes de ViceLink → Guardar una copia.

## Si falla

| Mensaje | Qué hacer |
|---|---|
| `-29004` o `-20970` al entrar | En diciembre de 2026 Apple rechaza algunos inicios de sesión de estas herramientas. No cambies la contraseña. En opciones avanzadas cambia Anisette de local a remoto (o al revés), reinicia y prueba unas horas después |
| «Maximum number of apps» | Un Apple ID gratuito admite 3 apps instaladas así. Quita otra |
| «App ID limit» | Hay un máximo de 10 identificadores nuevos por semana y ViceLink usa 2. Espera o usa otro Apple ID |
| Falla al instalar la extensión | Marca «Remove app extensions». Solo pierdes el seguimiento en la pantalla de bloqueo |
| No aparece el iPhone | Comprueba que iTunes o Finder lo ven y vuelve a Sideloadly |

Solo se ha probado con Sideloadly. El `.ipa` va sin firmar, así que otras herramientas parecidas deberían aceptarlo, pero no está comprobado.

## Primeros pasos

1. Elige idioma y consola, y di por qué capítulo vas y cuánta ayuda quieres. La app tapa lo que todavía no has jugado.
2. Si quieres que los trofeos se marquen solos: **Hoy → Conectar PlayStation**. Es opcional; lee antes [cómo funciona y qué riesgo tiene](../README.es.md#-privacidad-y-playstation).
3. Para que lea tu progreso de las capturas de la PS5: activa la subida automática en la PlayStation App (Biblioteca → Capturas) y en la consola (Ajustes → Capturas y transmisiones). Luego pausa el juego, entra en **Progress → Stats** y haz una captura.
