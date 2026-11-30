# Montaje local (sin Vercel ni Render)

Levanta **todo el sistema en un solo equipo Windows 10/11**: PostgreSQL + 12 microservicios + API Gateway + frontend React.

| Archivo | Para qué |
| :-- | :-- |
| `MONTAR-TODO.bat` | La primera vez: instala lo que falte (Java 21, Node.js LTS, PostgreSQL 16 con `winget`), crea la base `esports_arena`, compila el backend, instala el frontend y levanta todo. Pide permisos de administrador. |
| `LEVANTAR.bat` | Las siguientes veces (por ejemplo, en la presentación): solo levanta. **No necesita internet.** |
| `DETENER-TODO.bat` | Apaga los servicios y el frontend. PostgreSQL y los datos quedan. |

Al terminar se abre `http://localhost:5173`.

- Usuarios de prueba: se crean con los datos iniciales del backend; las contraseñas no se publican aquí.
- Swagger unificado: `http://localhost:8070/swagger-ui.html`.
- Logs de cada servicio: `%LOCALAPPDATA%\EsportsArena\logs`.

## Requisitos del equipo

- Windows 10/11 con `winget` (viene como "Instalador de aplicación" en Microsoft Store).
- 8 GB de RAM o más (son 13 procesos Java de ~300 MB).
- Internet solo la primera vez (descarga programas, Maven y dependencias).

## Si algo falla

- **PostgreSQL ya estaba instalado con otra clave**: en PowerShell, dentro de esta carpeta:
  `.\montar-todo.ps1 -ClaveDb "tuClave"`
- **Cambiaste código del backend**: `.\montar-todo.ps1 -Recompilar`
- **Un servicio no responde**: revisa su `.error.log` en la carpeta de logs.
- **Puerto ocupado**: ejecuta `DETENER-TODO.bat` y vuelve a levantar.
