# 04 — Contrato API REST (v1)

Base: `https://palma.r3smartcityvmp.com/api/v1` · JSON · Auth: `Authorization: Bearer <access_token>` salvo donde se indique.
Errores: `{ "error": { "code": "RESERVATION_CONFLICT", "message": "..." } }` con HTTP semántico (400/401/403/404/409/422/429/503).

**Límite de intentos.** `POST /auth/login`, `/auth/forgot-password` y `/auth/reset-password` están limitados por correo y por IP, y `POST /auth/register` por IP. La IP es la de la conexión; `X-Forwarded-For` solo cuenta si lo añade un proxy de confianza del servidor. Al superarlo: **429** con código `TOO_MANY_ATTEMPTS` y cabecera `Retry-After` (segundos). Sin esto, `/auth/login` es un banco de pruebas de contraseñas: nada impide probar diez mil por minuto, y ninguna política de contraseñas resiste eso.

## Auth (público)
| Método | Ruta | Body | Respuesta |
|---|---|---|---|
| POST | /auth/register | `{email, password, name?, city?}` | 201 `{user, accessToken, refreshToken}`. `email` ≤ 180 caracteres y `name` ≤ 120 (si no, 422 `VALIDATION_ERROR`); correo ya registrado, también si dos altas llegan a la vez: 409 `EMAIL_TAKEN` |
| POST | /auth/login | `{email, password}` | 200 `{user, accessToken, refreshToken}` |
| POST | /auth/refresh | `{refreshToken}` | 200 `{accessToken, refreshToken}` (rotación). Cada refresh token sirve **una vez**: de dos renovaciones con el mismo token solo una lo consigue; la otra recibe 401 y se cierran todas las sesiones del usuario. El cliente no debe lanzar dos renovaciones en paralelo |
| POST | /auth/forgot-password | `{email}` | 202 (siempre, sin revelar existencia) |
| POST | /auth/reset-password | `{token, newPassword}` | 200. El código sirve una vez; al cambiar la contraseña (por aquí o por `PATCH /me/password`) se anulan los demás códigos pendientes del usuario |
| POST | /auth/logout | `{refreshToken}` (autenticado) | 204 — revoca el refresh token |

**Ciudad en el registro (fase 4).** `city` es el slug de la ciudad de la app que da el alta
(el de su `CityConfig`). La app lo envía siempre; si falta, el servidor usa su ciudad por
defecto. Un slug desconocido devuelve `422 VALIDATION_ERROR`. La ciudad del usuario queda fijada
en el alta y es la que filtra después sus aparcamientos.

**Logout y bloqueo biométrico (RF-1.6, decisión 2026-10-31).** Con biometría activada, "cerrar
sesión" en la app es un **bloqueo local**: NO llama a `/auth/logout` y conserva el refresh token
cifrado en el dispositivo para reabrir la sesión con huella desde el login ("Entrar con huella").
`/auth/logout` (revocación real) se invoca solo al cerrar sesión **sin** biometría, en "Olvidar
este dispositivo" y en el borrado de cuenta. Desactivar la biometría en Ajustes no revoca nada.

## Comprobación de versión (público — actualización forzada, req. #2)
| Método | Ruta | Body | Respuesta |
|---|---|---|---|
| POST | /check_version | `{platform, version_code, build_number}` | `{latest_version, latest_build, force_update, url, client_known}` |

- `platform`: `android` \| `ios`. `version_code` (p. ej. `"1.0.0"`) y `build_number` (entero) del binario instalado (package_info_plus).
- `force_update=true` ⇒ actualización obligatoria (pantalla bloqueante). Si `latest_build > build_number` sin forzar ⇒ aviso descartable.
- `client_known=false` indica que el backend no reconoce esa combinación plataforma/versión (cliente no registrado en `app_versions`).
- `url`: enlace de la tienda para actualizar. Las URLs legales (términos/privacidad) **no** van aquí: la app las toma de `CityConfig` (flavor).

## Bootstrap de sesión (autenticado — req. #4)
| Método | Ruta | Respuesta |
|---|---|---|
| GET | /bootstrap | Una sola llamada tras login/restauración: |

```json
{
  "user": { "id":"…","email":"…","name":"…","phone":"…","notificationsEnabled":true,"locale":null },
  "params": {
    "reservationWindowMin": 30, "maxUseMin": 840,
    "reservationWarningsMin": [10,5], "useWarningsMin": [30,15,5],
    "overstayIntervalMin": 30
  },
  "stats": { "totalUses": 12, "totalMinutes": 940, "favoriteParkingId": "…" },
  "currentReservation": { "id":"…", "status":"active", "expiresAt":"…", "maxUntil":"…" },
  "account": { "status": "active", "suspendedUntil": null }
}
```
`currentReservation: null` si no hay uso en curso. Si existe, la app navega al uso activo y bloquea nuevas reservas (además el backend responde 409).

`account.status` es `active` o `suspended` (sanción vigente: no puede reservar, `403 ACCOUNT_SUSPENDED`); `suspendedUntil` es el fin de la sanción en ISO-8601 UTC, o `null` si no tiene fecha o no hay sanción. Un backend sin sanciones responde siempre `active`. Al caducar una reserva sin abrir la app cierra la sesión y vuelve al login; antes vuelve a pedir `/bootstrap` y, si la cuenta quedó `suspended` (Palma), el aviso del login dice hasta cuándo.

## Usuario (autenticado)
| Método | Ruta | Notas |
|---|---|---|
| GET | /me | Perfil |
| PATCH | /me/preferences | `{notificationsEnabled?, locale?}` — conmutadores de ajustes (RF-6.2/6.3) |
| POST | /me/change-password | `{currentPassword, newPassword, refreshToken?}` → 204. 422 `INVALID_CREDENTIALS` (la actual no coincide), `SAME_PASSWORD` o `WEAK_PASSWORD`; 429 `TOO_MANY_ATTEMPTS` |
| DELETE | /me | `{password}` → 204. 422 `INVALID_CREDENTIALS`; 409 `RESERVATION_CONFLICT` si hay una reserva en curso; 429 `TOO_MANY_ATTEMPTS` |

**Cambio de contraseña y baja (RF-1.7, fase 4).** Las dos piden la contraseña aunque haya sesión:
un móvil desbloqueado no debe bastar. Si no coincide responden **422**, no 401: en una ruta con
sesión, 401 significa "el token ya no vale" y el cliente renovaría la sesión en vez de avisar.
Los fallos tienen cupo propio por usuario (5 en 15 min).

- **Cambio de contraseña**: cierra todas las sesiones del usuario salvo la del `refreshToken`
  enviado (el del dispositivo que hace el cambio), si es suyo. Los demás dispositivos reciben 401
  al renovar y vuelven al login.
- **Baja**: la cuenta deja de existir en el acto (el access token en curso también deja de valer)
  y el correo queda libre para un alta nueva. Se borran favoritos, sesiones y datos personales;
  las reservas pasadas se conservan sin datos personales. Con una reserva en curso no hay baja:
  antes hay que finalizarla o cancelarla.
- En la app las dos pantallas piden correo y contraseña y son accesibles también sin sesión, así
  que el cliente abre una sesión efímera con esas credenciales (`POST /auth/login`), hace la
  operación con ella y no la guarda.

## Parkings (autenticado)
| Método | Ruta | Notas |
|---|---|---|
| GET | /parkings?city=<slug>&lat=&lng=&q=&onlyAvailable= | Lista de la ciudad del flavor con `availableSpots` y `distanceMeters` si hay lat/lng; ordenable por distancia (lista de "más cercanos"). Polling cada 30 s |
| GET | /parkings/{id} | Ficha completa |
| PUT/DELETE | /parkings/{id}/favorite | Marcar/desmarcar favorito |
| GET | /me/favorites | Lista de favoritos |

Respuesta de parking:
```json
{
  "id": "…", "name": "Atocha Norte", "address": "…",
  "lat": 40.406, "lng": -3.689,
  "totalSpots": 20, "availableSpots": 7,
  "status": "operational", "allowedTypes": ["scooter","bike","ebike"],
  "openingHours": null, "photos": [], "isFavorite": true
}
```

## Reservas (autenticado)
| Método | Ruta | Notas |
|---|---|---|
| POST | /reservations | `{parkingId}` → 201 reserva `pending`. 409 `RESERVATION_CONFLICT` si ya hay activa; 409 `PARKING_FULL` si sin plazas; 422 si parking no operativo; 503 si el servidor no puede dejar programada la caducidad (no queda nada reservado: reintentar) |
| GET | /reservations/current | 200 reserva `pending`/`active` o 404 |
| GET | /reservations?from=&to=&status=&page= | Historial paginado en JSON; por defecto `from = now − 3 meses` (req. #8). `page` fuera de rango no es un error: se sirve la última página atendida (vacía) |
| POST | /reservations/{id}/cancel | Solo `pending` → `cancelled`; si no, 409 |
| POST | /reservations/{id}/checkout | Solo `active` + confirmación usuario → `completed` |

Respuesta de reserva:
```json
{
  "id": "…", "parkingId": "…", "parkingName": "Atocha Norte", "parkingAddress": "…",
  "status": "pending",
  "createdAt": "2026-07-11T10:00:00+00:00",
  "expiresAt": "2026-07-11T10:30:00+00:00",
  "checkinAt": null, "maxUntil": null, "checkoutAt": null,
  "priceCents": 0, "currency": "EUR"
}
```
**Todas las fechas van en UTC con la zona explícita** (`+00:00`). Sin ella, el
móvil las interpreta como hora local y las cuentas atrás salen desviadas.

## Acceso: abrir puerta (autenticado)
| Método | Ruta | Body | Notas |
|---|---|---|---|
| POST | /reservations/{id}/open | `{doorId?}` | Acciona la puerta. **La primera apertura con éxito es el check-in**: `pending → active`, fija `checkinAt` y `maxUntil = checkinAt + maxUseMin`. Con la reserva ya `active` solo abre (entradas y salidas intermedias), sin cambiar de estado. Una reserva `pending` cuya ventana ya ha pasado no abre aunque el servidor aún no la haya marcado caducada: 409 `RESERVATION_INVALID_STATE`. `doorId` debe ser una puerta del aparcamiento de la reserva: si no, 422 `VALIDATION_ERROR` |

Respuesta:
```json
{ "result": "opened", "reservation": { …reserva actualizada… } }
```

- `result`: `opened` \| `failed` \| `timeout`.
- Errores: 409 `RESERVATION_INVALID_STATE` si la reserva no está `pending` ni `active`; 503 `GATEWAY_UNAVAILABLE` si la pasarela no responde (RF-4.7).
- **Toda apertura se audita** en `access_events`, tenga éxito o no: es la única prueba de lo ocurrido si alguien reclama.
- Si la pasarela falla, la reserva **no** cambia de estado: no se puede dar por empezado un uso cuya puerta nunca se abrió.

> **Nota de la fase 3.** Este endpoint faltaba en el contrato, aunque la máquina de estados de `03-MODELO-DATOS.md` (`pending → active` por "open OK") y el plan de fases lo daban por hecho. Se define aquí antes de implementarlo.
**La app calcula cuentas atrás contra `expiresAt`/`maxUntil` del