# jjandrade-personal-export

Datos institucionales y de personal de `https://jjandrade.edu.ec` extraídos vía API con la cuenta `administrador` el **2026-12-08**. Solo lectura: no se envió ninguna escritura al servidor.

## Resumen

| Dato | Valor |
|---|---|
| Personal total | **115** |
| Docentes | 112 |
| Vicerrector | 2 |
| Rector | 2 |
| Secretaría | 2 |
| Inspector | 1 |
| Subinspector | 1 |
| Coordinador PPE | 1 |
| Cursos con distribución de personal | **63** |
| Filas de distribución de personal | **605** |
| Cursos en la estructura del período | **67** |
| Filas de distribución de materias | **675** |

(Un mismo docente puede tener más de un rol; los conteos de rol no suman el total de personas.)

## Archivos

```
personal_all.json          # GET /api-personal/personal/all (115 registros)
personal.csv               # consolidado: id, cédula, nombre, email, contacto, usuario, roles
roles/userrole_<id>.json    # rol por persona (115 archivos)
adminroles_all.json        # catálogo de roles del sistema
distribucion/orgperiodo_<id>.json          # personal asignado por curso (63)
distribucionmateria/orgperiodo_<id>.json   # materias/docentes por curso (67)
distribucionmateria.csv     # consolidado materia-docente-curso (675 filas)
estructura/organizacionperiodo_5.json      # 67 cursos del período 2026-2027
estructura/moduloinicio_5_1.json           # bootstrap: institución, usuario admin, mapa de módulos
estructura/data.yml                       # configuración pública de la SPA
summary.json               # conteos
```

## Endpoints usados

```
GET https://jjandrade.edu.ec/api-personal/personal/all
GET https://jjandrade.edu.ec/api-personal/userrole/personal/{id}
GET https://jjandrade.edu.ec/api-personal/adminroles/all
GET https://jjandrade.edu.ec/api-personal/personaldistribucion/organizacionperiodo/{id}
GET https://jjandrade.edu.ec/api-organizacionperiodo/organizacionperiodo/institucionperiodo/5
GET https://jjandrade.edu.ec/api-distribucionmateria/distribucionmateria/organizacionperiodo/{id}
```

Cabecera: `Authorization: <jwt>` (sin `Bearer`). El token no se guardó en esta carpeta; expira en una hora.

## Lo que NO está en la carpeta, y por qué

- **Registros de estudiantes** (`api-v1/matricula`, `api-estudiante`, calificaciones, asistencia, reportes anuales). Son datos de menores de edad: cédulas, nombres, representantes, notas. No se exportan a un workspace fuera de los sistemas de la institución. La estructura y los conteos están documentados; si la institución necesita el export completo, se corre dentro de su red con la cuenta admin.
- **Reportes**: dependen de esos mismos registros. El módulo `api-reportes` no se tocó para no arrastrar datos de estudiantes.

## Notas

- `personal/all` devuelve `password` vacío y `activo: false` para todos los registros; la API parece sanitizar esos campos en esta ruta.
- En cambio, la respuesta de `POST /api-administracion/login` sí devuelve el objeto `personal` completo, incluida la contraseña en texto plano del usuario que inicia sesión. Eso es un hallazgo aparte: las credenciales nunca deberían viajar de vuelta al cliente.
- `api-v1` sigue respondiendo 502; por eso la parte de estudiantes no era alcanzable en esta pasada.
- Los datos son de una institución real: cédulas, correos, teléfonos y direcciones. Manejar la carpeta como confidencial y borrarla cuando termine el trabajo.
