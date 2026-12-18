/*********************************************************
*        Estudiante: Rolando Enrique Mayorga Mena        *
*                  Fecha: 17/04/2026                     *
*             Asignatura: Base de Datos I                *
*        Examen práctico - Base de datos Northwind       *
*                                                        *
*                    Descripción:                        *                      
* Determinar cuántos productos nunca han sido vendidos   *
* con descuento, utilizando la base de datos Northwind.  *
*********************************************************/


/*********************************************************
*                  Consulta Asignada:                    *
* ¿Cuántos productos nunca se han vendido con descuento? *
*********************************************************/

SELECT COUNT(*) AS Productos_Sin_Descuento
FROM Products p
WHERE NOT EXISTS (
    SELECT *
    FROM [Order Details] od
    WHERE od.ProductID = p.ProductID
      AND od.Discount > 0
);
