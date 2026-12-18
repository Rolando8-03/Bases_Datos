# Bases de Datos

Prácticas SQL de **CNU0325 · Base de Datos I** y **SIS0211 · Administración y Gestión de Bases de Datos**. Cada carpeta mantiene su código de asignatura.

- [Base de Datos I](CNU0325_Base_Datos_I/) reúne consultas y prácticas del curso. El [modelo de mantenimiento](https://github.com/Rolando8-03/Mantenimiento_Correctivo_Preventivo) tiene repositorio propio.
- [Administración y Gestión de Bases de Datos](SIS0211_Gestion_Datos/) contiene laboratorios y dos casos completos en `proyectos/`.

## Casos en SQL Server

En SQL Server Management Studio o `sqlcmd`, usa una instancia de prácticas para ejecutar `TechNova_Inicio_Local.sql` o `Prestamos_Inicio_Local.sql`. TechNova prepara las bases Central y Bodega y carga datos de muestra. Préstamos incluye sus datos de prueba en el mismo archivo, con esquema, conciliación, particionamiento y auditoría de pagos. Los scripts crean bases con sus propios nombres, así que conviene partir de una instancia sin las bases de una ejecución anterior.

Los archivos completos conservan las actividades de la asignatura. Para probar servidores vinculados de TechNova, activa SQLCMD y proporciona `VentasClave`, `InventarioClave`, `ConsultaClave` y `ServidorBodega` para un entorno autorizado. El guion completo de Préstamos se ejecuta por las secciones indicadas. Agent, Database Mail y Extended Events requieren una instancia de laboratorio con esos componentes y las credenciales configuradas.
