/******************************************************************************************
*                                                                                        *
*        TALLER: FUNCIONES DE AGREGADO - BASE DE DATOS NORTHWIND                          *
*                                                                                        *
*  Estudiante: Rolando Enrique Mayorga Mena                                              *
*  Fecha: 06 de abril de 2026                                                            *
*                                                                                        *
******************************************************************************************/

USE NORTHWIND
GO

/************************************************************
* 1. REQUERIMIENTO DE INFORMACIÓN
************************************************************/

-- Se requiere obtener el nombre de cada cliente, la cantidad total de pedidos
-- realizados y el monto total gastado, considerando únicamente los pedidos
-- realizados entre los años 1997 y 1998. Esta información permitirá identificar
-- los clientes más importantes para la empresa.

/************************************************************
* 2. DISEÑO DE LA SOLUCIÓN SQL
************************************************************/

-- Consulta que resuelve el requerimiento

SELECT 
    c.CompanyName AS Cliente,
    COUNT(o.OrderID) AS TotalPedidos,
    SUM(od.UnitPrice * od.Quantity) AS TotalGastado
FROM Customers c
INNER JOIN Orders o 
    ON c.CustomerID = o.CustomerID
INNER JOIN [Order Details] od 
    ON o.OrderID = od.OrderID
WHERE YEAR(o.OrderDate) BETWEEN 1997 AND 1998
GROUP BY c.CompanyName;

-- Explicación breve dentro del código:
-- COUNT(): calcula la cantidad total de pedidos por cliente
-- SUM(): calcula el monto total gastado por cliente
-- JOIN: permite relacionar clientes, pedidos y detalles de pedidos
-- GROUP BY: agrupa los resultados por cliente


/************************************************************
* 3. EXPLICACIÓN DE LA SOLUCIÓN
************************************************************/

-- La consulta responde al requerimiento al combinar tres tablas principales:
-- Customers, Orders y Order Details, permitiendo obtener información completa
-- sobre las compras realizadas por cada cliente.

-- Se utiliza COUNT para determinar la cantidad de pedidos realizados por cada cliente,
-- y SUM para calcular el total de dinero gastado, multiplicando el precio unitario
-- por la cantidad de productos en cada pedido.

-- Se aplica un filtro por fecha para considerar únicamente los pedidos entre 1997 y 1998,
-- lo que permite enfocar el análisis en un periodo específico.

-- La cláusula GROUP BY agrupa los resultados por cliente, permitiendo obtener
-- un resumen consolidado por cada uno.

-- La decisión de utilizar JOIN se debe a la necesidad de integrar información
-- distribuida en varias tablas, lo cual es fundamental en bases de datos relacionales.


/************************************************************
* 4. RESULTADOS ESPERADOS
************************************************************/

-- La consulta devolverá una tabla con las siguientes columnas:

-- Cliente: Nombre de la empresa cliente
-- TotalPedidos: Número total de pedidos realizados por el cliente
-- TotalGastado: Monto total en dinero que el cliente ha gastado

-- Este resultado permitirá identificar:
-- - Los clientes más activos (mayor cantidad de pedidos)
-- - Los clientes más rentables (mayor gasto total)

-- No es necesario ejecutar la consulta para este apartado, ya que se describe
-- el tipo de información que se espera obtener.