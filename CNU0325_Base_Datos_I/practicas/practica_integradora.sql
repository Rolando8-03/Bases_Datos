/******************************************************************************************
*        PRÁCTICA INTEGRADORA: SUBCONSULTAS - NORTHWIND                                   *
*        Estudiante: Rolando Enrique Mayorga Mena                                         *
******************************************************************************************/

/******************************************************************************************
* EJERCICIO 1
* Objetivo: Contar cuántos pedidos superan el promedio general de los montos de pedidos.
*
* Lógica:
* 1. Se calcula el total de cada pedido desde [Order Details]
* 2. Se obtiene el promedio de todos los pedidos
* 3. Se cuentan los pedidos cuyo total es mayor al promedio
******************************************************************************************/

SELECT COUNT(*) AS TotalPedidosSobrePromedio
FROM (
    SELECT 
        od.OrderID,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS TotalPedido
    FROM [Order Details] od
    GROUP BY od.OrderID
    HAVING SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) > (
        SELECT AVG(Total)
        FROM (
            SELECT SUM(UnitPrice * Quantity * (1 - Discount)) AS Total
            FROM [Order Details]
            GROUP BY OrderID
        ) AS Promedio
    )
) AS Resultado;



/******************************************************************************************
* EJERCICIO 2
* Objetivo: Obtener productos cuyo precio es superior al promedio general.
*
* Lógica:
* - Se calcula el promedio de precios en Products
* - Se comparan los precios individuales contra ese promedio
******************************************************************************************/

SELECT ProductName, UnitPrice
FROM Products
WHERE UnitPrice > (
    SELECT AVG(UnitPrice)
    FROM Products
);



/******************************************************************************************
* EJERCICIO 3
* Objetivo: Identificar clientes cuyos pedidos superan el promedio general de pedidos.
*
* Lógica:
* 1. Se calcula el total de cada pedido
* 2. Se filtran los pedidos mayores al promedio
* 3. Se relacionan esos pedidos con los clientes
******************************************************************************************/

SELECT DISTINCT c.CompanyName
FROM Customers c
INNER JOIN Orders o 
    ON c.CustomerID = o.CustomerID
WHERE o.OrderID IN (
    SELECT OrderID
    FROM (
        SELECT OrderID, SUM(UnitPrice * Quantity * (1 - Discount)) AS TotalPedido
        FROM [Order Details]
        GROUP BY OrderID
    ) AS Pedidos
    WHERE TotalPedido > (
        SELECT AVG(TotalPedido)
        FROM (
            SELECT SUM(UnitPrice * Quantity * (1 - Discount)) AS TotalPedido
            FROM [Order Details]
            GROUP BY OrderID
        ) AS Promedio
    )
);



/******************************************************************************************
* EJERCICIO 4
* Objetivo: Encontrar empleados con más pedidos que el promedio de empleados.
*
* Lógica:
* 1. Se cuentan los pedidos por empleado
* 2. Se calcula el promedio de pedidos por empleado
* 3. Se comparan ambos valores
******************************************************************************************/

SELECT 
    e.FirstName,
    e.LastName,
    COUNT(o.OrderID) AS TotalPedidos
FROM Employees e
INNER JOIN Orders o 
    ON e.EmployeeID = o.EmployeeID
GROUP BY e.EmployeeID, e.FirstName, e.LastName
HAVING COUNT(o.OrderID) > (
    SELECT AVG(Cantidad)
    FROM (
        SELECT COUNT(OrderID) AS Cantidad
        FROM Orders
        GROUP BY EmployeeID
    ) AS Promedio
);



/******************************************************************************************
* EJERCICIO 5
* Objetivo: Encontrar productos que nunca han sido vendidos.
*
* Lógica:
* - Se usa NOT EXISTS para verificar productos que no aparecen en Order Details
******************************************************************************************/

SELECT ProductName
FROM Products p
WHERE NOT EXISTS (
    SELECT 1
    FROM [Order Details] od
    WHERE od.ProductID = p.ProductID
);



/******************************************************************************************
* EJERCICIO 6
* Objetivo: Encontrar clientes que han comprado todos los productos de una categoría.
*
* Lógica:
* 1. Se listan los productos de la categoría seleccionada
* 2. Se verifica que NO exista ningún producto que el cliente no haya comprado
* 3. Si no existe ninguno faltante, el cliente cumple la condición
*
* Técnica utilizada:
* - Doble subconsulta correlacionada con NOT EXISTS
******************************************************************************************/

SELECT c.CompanyName
FROM Customers c
WHERE NOT EXISTS (
    SELECT p.ProductID
    FROM Products p
    WHERE p.CategoryID = 1
    AND NOT EXISTS (
        SELECT 1
        FROM Orders o
        INNER JOIN [Order Details] od 
            ON o.OrderID = od.OrderID
        WHERE o.CustomerID = c.CustomerID
        AND od.ProductID = p.ProductID
    )
);