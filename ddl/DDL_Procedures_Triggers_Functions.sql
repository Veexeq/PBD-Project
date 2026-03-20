-- Moduł sprzedaży --

CREATE FUNCTION f_CheckProductAvailability(@ProductID INT)
RETURNS INT
AS
BEGIN
    DECLARE @Quantity INT;

    SELECT @Quantity = Quantity
    FROM ProductsMagazine
    WHERE ProductID = @ProductID;

    RETURN ISNULL(@Quantity, 0);
END;
GO

CREATE FUNCTION f_CalculateOrderValue(@OrderID INT)
RETURNS MONEY
AS
BEGIN
    DECLARE @TotalValue MONEY;

    SELECT @TotalValue = SUM(Quantity * UnitPrice * (1.0 - (DiscountPercentage / 100.0)))
    FROM OrderDetails
    WHERE OrderID = @OrderID;

    RETURN ISNULL(@TotalValue, 0);
END;
GO

CREATE TRIGGER trg_Orders_UpdateStatusHistory
ON Orders
AFTER INSERT, UPDATE
AS 
BEGIN
    SET NOCOUNT ON;

    -- 1. UPDATE (czyli w temporalnej tabeli `deleted` znajduje się wpis - stary status)
    IF UPDATE(StatusID) AND EXISTS(SELECT 1 FROM deleted)
    BEGIN
        UPDATE H
        SET EndDate = GETDATE()
        FROM OrderStatusHistories AS H
        JOIN deleted AS D ON H.OrderID = D.OrderID
        WHERE H.EndDate IS NULL;

        INSERT INTO OrderStatusHistories (OrderID, StatusID, BeginningDate, EndDate)
        SELECT I.OrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END

    -- 2. INSERT (czyli nowy wpis, otwieramy historię)
    ELSE IF NOT EXISTS(SELECT 1 FROM deleted)
    BEGIN
        INSERT INTO OrderStatusHistories (OrderID, StatusID, BeginningDate, EndDate)
        SELECT I.OrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END
END;
GO

CREATE PROCEDURE sp_PlaceClientOrder
    @CustomerID INT,
    @EmployeeID INT,
    @ProductsJSON NVARCHAR(MAX)
AS 
BEGIN
    SET NOCOUNT ON;

    DECLARE @NewOrderID INT;

    -- Tworzymy tabelę produktów z zamówienia, rozpakujemy tutaj JSONa
    DECLARE @OrderItems TABLE (
        ProductID INT,
        Quantity INT
    );

    -- Rozpakowanie JSONa do tabeli zmiennej
    INSERT INTO @OrderItems (ProductID, Quantity)
    SELECT ProductID, Quantity
    FROM OPENJSON(@ProductsJSON)
    WITH (
        ProductID INT '$.ProductID',
        Quantity INT '$.Quantity'
    );

    -- Rozpoczynamy transakcję aby utrzymać atomowość
    BEGIN TRY
        BEGIN TRANSACTION;

        -- Szukamy wszystkich produktów, których liczność w zamówieniu 
        -- przekracza stany magazynowe
        INSERT INTO SystemLogs (Module, LogType, Message)
        SELECT
            'Sales',
            'Low Stock Alert',
            'Not enough inventory in stock to process the order. Product: ' + p.ProductName + 
            '. Needed: ' + CAST(i.Quantity AS VARCHAR) + 
            ', Available: ' + CAST(ISNULL(pm.Quantity, 0) AS VARCHAR)
        FROM @OrderItems AS i
        LEFT JOIN ProductsMagazine pm ON i.ProductID = pm.ProductID
        JOIN Products AS p ON i.ProductID = p.ProductID
        WHERE i.Quantity > ISNULL(pm.Quantity, 0);

        -- Sprawdzamy, czy coś wpadło do logów
        IF @@ROWCOUNT > 0
        BEGIN
            PRINT 'Caution: not enough inventory in stock, saved information in System Logs.';
        END

        -- Dodajemy rekord do Orders
        INSERT INTO Orders (CustomerID, EmployeeID, StatusID, OrderDate)
        VALUES (@CustomerID, @EmployeeID, 1, GETDATE());

        -- Pobieramy informację o ID naszego świeżo dodanego zamówienia
        SET @NewOrderID = SCOPE_IDENTITY();

        -- Uzupełniamy OrderDetails
        INSERT INTO OrderDetails(OrderID, ProductID, Quantity, UnitPrice, DiscountPercentage)
        SELECT
            @NewOrderID,
            i.ProductID,
            i.Quantity,
            p.UnitPrice,
            0
        FROM @OrderItems AS i
        JOIN Products AS p ON i.ProductID = p.ProductID;

        COMMIT TRANSACTION;

        -- Zwracamy ID nowego zamówienia
        SELECT @NewOrderID AS CreatedOrderID;

    END TRY
    BEGIN CATCH
        -- W razie błędu cofamy całą transakcję
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE TRIGGER trg_Orders_PreventModifyingCompletedOrders
ON Orders
INSTEAD OF UPDATE, DELETE
AS 
BEGIN
    SET NOCOUNT ON;

    -- Sprawdzamy, czy wśród zmodyfikowanych rekordów są jakieś z datą zakończenia
    IF EXISTS (SELECT 1 FROM deleted WHERE CompletionDate IS NOT NULL)
    BEGIN
        RAISERROR ('Completed orders cannot be modified nor deleted (CompletionDate is NOT NULL).', 16, 1);
        RETURN;
    END

    -- Jeśli test przeszedł, należy ręcznie wykonać przejętą przez trigger operację

    -- Scenariusz 1: usuwano zamówienie
    IF EXISTS (SELECT 1 FROM deleted) AND NOT EXISTS (SELECT 1 FROM inserted)
    BEGIN
        DELETE FROM Orders
        WHERE OrderID IN (SELECT OrderID FROM deleted);
    END

    -- Scenariusz 2: wykonywano UPDATE
    ELSE IF EXISTS (SELECT 1 FROM inserted)
    BEGIN
        UPDATE Orders
        SET
            CustomerID = I.CustomerID,
            EmployeeID = I.EmployeeID,
            StatusID = I.StatusID,
            OrderDate = I.OrderDate,
            ExpectedCompletionDate = I.ExpectedCompletionDate,
            CompletionDate = I.CompletionDate
        FROM Orders AS O
        JOIN inserted AS I ON O.OrderID = I.OrderID;
    END
END;
GO

CREATE TRIGGER trg_ProductsMagazine_CheckStock_Levels_Alert
ON ProductsMagazine
AFTER UPDATE
AS 
BEGIN
    SET NOCOUNT ON;

    INSERT INTO SystemLogs (Module, LogType, Message)
    SELECT
        'Warehouse',
        'Low Stock Alert',
        'Low inventory in stock of product with an ID: ' + CAST(i.ProductID AS VARCHAR) + 
        '. Currently in stock: ' + CAST(i.Quantity AS VARCHAR) + 
        '. Resupply Threshold: ' + CAST(i.ResupplyThreshold AS VARCHAR)
    FROM inserted AS i
    JOIN deleted AS d ON i.ProductID = d.ProductID
    WHERE 
        i.Quantity < i.ResupplyThreshold
        AND d.Quantity >= d.ResupplyThreshold;
END;
GO

CREATE PROCEDURE sp_ProcessOrderShipment
    @OrderID INT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Sprawdzanie, czy zamówienie istnieje i nie jest zamknięte
        IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = @OrderID)
        THROW 50001, 'An order with this ID does not exist.', 1;
        
        IF EXISTS (SELECT 1 FROM Orders WHERE OrderID = @OrderID AND CompletionDate IS NOT NULL)
        THROW 50002, 'An order with this ID has been closed already.', 1;
    
        -- Aktualizacja stanu magazynowego
        UPDATE pm
        SET pm.Quantity = pm.Quantity - od.Quantity
        FROM ProductsMagazine AS pm
        JOIN OrderDetails AS od ON pm.ProductID = od.ProductID
        WHERE od.OrderID = @OrderID;

        -- Sprawdzenie, czy nie zeszliśmy poniżej zera
        IF EXISTS (SELECT 1 FROM ProductsMagazine WHERE Quantity < 0)
        BEGIN
            RAISERROR('Critical error: an attempt of shipping this order 
                would cause a negative inventory state. Rolling back.', 16, 1);
        END

        -- Zmiana statusu na zakończone (status o id = 3)
        UPDATE Orders
        SET
            StatusID = 3,
            CompletionDate = GETDATE()
        WHERE OrderID = @OrderID;

        COMMIT TRANSACTION;

        PRINT 'Order of ID ' + CAST(@OrderID AS VARCHAR) + ' has been successfully shipped.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Moduł produkcji --

CREATE FUNCTION f_EstimateProductionTime(@ProductID INT, @Quantity INT)
RETURNS INT
AS
BEGIN
    DECLARE @TimePerUnit INT;
    SELECT @TimePerUnit = ProductionTime FROM Products WHERE ProductID = @ProductID;
    RETURN ISNULL(@TimePerUnit * @Quantity, 0);
END;
GO

CREATE FUNCTION f_CalculateMaterialCostOfProduct(@ProductID INT)
RETURNS MONEY
AS
BEGIN
    DECLARE @MaterialCost MONEY;

    SELECT @MaterialCost = SUM(pr.Quantity * p.UnitPrice)
    FROM ProductRecipes pr
    JOIN Parts p ON pr.PartID = p.PartID
    WHERE pr.ProductID = @ProductID;

    RETURN ISNULL(@MaterialCost, 0);
END;
GO

CREATE FUNCTION f_CalculateProductionCostOfProduct(@ProductID INT)
RETURNS MONEY
AS
BEGIN
    DECLARE @LaborCost MONEY;
    DECLARE @MaterialCost MONEY;

    SELECT @LaborCost = LaborPrice FROM Products WHERE ProductID = @ProductID;
    
    SET @MaterialCost = dbo.f_CalculateMaterialCostOfProduct(@ProductID);

    RETURN ISNULL(@LaborCost, 0) + @MaterialCost;
END;
GO

-- Typ boolean obsługujemy typem `BIT`, gdzie 1 = true, 2 = false
CREATE FUNCTION f_IsEmployeeAvailable(@EmployeeID INT)
RETURNS BIT
AS
BEGIN
    -- Pracownik jest zajęty, jeśli ma przypisane zamówienie, 
    -- które ma datę rozpoczęcia, lecz brak mu daty zakończenia
    IF EXISTS (
        SELECT 1 
        FROM ProductionOrders 
        WHERE AssignedEmployeeID = @EmployeeID 
          AND BeginningDate IS NOT NULL 
          AND CompletionDate IS NULL
    )
    BEGIN
        RETURN 0;
    END

    RETURN 1; 
END;
GO

CREATE TRIGGER trg_ProductionOrders_UpdateStatusHistory
ON ProductionOrders
AFTER INSERT, UPDATE
AS 
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(StatusID) AND EXISTS(SELECT 1 FROM deleted)
    BEGIN
        UPDATE H
        SET EndDate = GETDATE()
        FROM ProductionOrderStatusHistories AS H
        JOIN deleted AS D ON H.ProductionOrderID = D.ProductionOrderID
        WHERE H.EndDate IS NULL;

        INSERT INTO ProductionOrderStatusHistories (ProductionOrderID, StatusID, BeginningDate, EndDate)
        SELECT I.ProductionOrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END
    ELSE IF NOT EXISTS(SELECT 1 FROM deleted)
    BEGIN
        INSERT INTO ProductionOrderStatusHistories (ProductionOrderID, StatusID, BeginningDate, EndDate)
        SELECT I.ProductionOrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END
END;
GO

CREATE TRIGGER trg_ProductionOrders_PreventModifyingCompletedOrders
ON ProductionOrders
INSTEAD OF UPDATE, DELETE
AS 
BEGIN
    SET NOCOUNT ON;

    -- Wyrzuć błąd, jeśli dany ProductionOrder jest już zakończony
    IF EXISTS (SELECT 1 FROM deleted WHERE CompletionDate IS NOT NULL)
    BEGIN
        RAISERROR ('Completed production orders cannot be modified nor deleted.', 16, 1);
        RETURN;
    END

    -- W przeciwnym wypadku wykonaj logikę, która miała być wykonana

    -- Scenariusz A: usuwanie z relacji
    IF EXISTS (SELECT 1 FROM deleted) AND NOT EXISTS (SELECT 1 FROM inserted)
    BEGIN
        DELETE FROM ProductionOrders WHERE ProductionOrderID IN (SELECT ProductionOrderID FROM deleted);
    END

    -- Scenariusz B: INSERT do relacji
    ELSE IF EXISTS (SELECT 1 FROM inserted)
    BEGIN
        UPDATE ProductionOrders
        SET AssignedEmployeeID = I.AssignedEmployeeID, ProductID = I.ProductID, StatusID = I.StatusID,
            Quantity = I.Quantity, CreatedDate = I.CreatedDate, BeginningDate = I.BeginningDate, CompletionDate = I.CompletionDate
        FROM ProductionOrders O JOIN inserted I ON O.ProductionOrderID = I.ProductionOrderID;
    END
END;
GO

-- Planowanie produkcji
CREATE PROCEDURE sp_CreateProductionOrder
    @ProductID INT,
    @Quantity INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        -- Wrzuć logi z ostrzeżeniami o częściach. których brakuje do
        -- wykonania danego zamówienia
        INSERT INTO SystemLogs (Module, LogType, Message)
        SELECT 
            'Production', 
            'Material Shortage',
            'Plan: Not enough parts for Product ID ' + CAST(@ProductID AS VARCHAR) + 
            '. Part: ' + p.PartName + 
            '. Needed: ' + CAST(pr.Quantity * @Quantity AS VARCHAR) + 
            ', Available: ' + CAST(ISNULL(pm.Quantity, 0) AS VARCHAR)
        FROM ProductRecipes pr
        JOIN Parts p ON pr.PartID = p.PartID
        LEFT JOIN PartsMagazine pm ON p.PartID = pm.PartID
        WHERE pr.ProductID = @ProductID
          AND (pr.Quantity * @Quantity) > ISNULL(pm.Quantity, 0);

        -- Stworzenie rekordu w relacji ProductionOrders
        INSERT INTO ProductionOrders (ProductID, Quantity, StatusID, CreatedDate)
        
        -- Wstawiamy stan o ID 1, czyli pierwszy w kolejności
        VALUES (@ProductID, @Quantity, 1, GETDATE());

        DECLARE @NewID INT = SCOPE_IDENTITY();

        COMMIT TRANSACTION;
        SELECT @NewID AS CreatedProductionOrderID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Rozpoczęcie produkcji
CREATE PROCEDURE sp_StartProduction
    @ProductionOrderID INT,
    @EmployeeID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        -- Walidacja, czy pracownik spełnia wymagania (nie pracuje nad innym
        -- zamówieniem ORAZ MA ODPOWIEDNIE `OccupationID` - TODO)
        IF dbo.f_IsEmployeeAvailable(@EmployeeID) = 0
            THROW 50001, 'This employee is currently busy with another active order.', 1;

        DECLARE @ProductID INT, @QtyToProduce INT;
        SELECT @ProductID = ProductID, @QtyToProduce = Quantity 
        FROM ProductionOrders WHERE ProductionOrderID = @ProductionOrderID;

        IF @ProductID IS NULL THROW 50002, 'Production Order not found.', 1;

        -- Walidacja, czy aktualnie mamy wystarczająco dużo części
        IF EXISTS (
            SELECT 1
            FROM ProductRecipes pr
            LEFT JOIN PartsMagazine pm ON pr.PartID = pm.PartID
            WHERE pr.ProductID = @ProductID
              AND (pr.Quantity * @QtyToProduce) > ISNULL(pm.Quantity, 0)
        )
        BEGIN
            THROW 50003, 'Cannot start production: Missing parts in PartsMagazine.', 1;
        END

        -- Zużycie części, uszczuplenie PartsMagazine
        UPDATE pm
        SET pm.Quantity = pm.Quantity - (pr.Quantity * @QtyToProduce)
        FROM PartsMagazine pm
        JOIN ProductRecipes pr ON pm.PartID = pr.PartID
        WHERE pr.ProductID = @ProductID;

        -- Aktualizacja zamówienia, zmiana statusu na "ongoing", lub coś w tym styli
        UPDATE ProductionOrders
        SET 
            -- Zakładam, że status o ID = 2 odpowiada "w trakcie"
            StatusID = 2, 
            BeginningDate = GETDATE(),
            AssignedEmployeeID = @EmployeeID
        WHERE ProductionOrderID = @ProductionOrderID;

        COMMIT TRANSACTION;
        PRINT 'Production started. Parts consumed. Employee assigned.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Finalizacja zamówienia produkcyjnego
CREATE PROCEDURE sp_CompleteProduction
    @ProductionOrderID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        DECLARE @ProductID INT, @Quantity INT;
        SELECT @ProductID = ProductID, @Quantity = Quantity
        FROM ProductionOrders WHERE ProductionOrderID = @ProductionOrderID;

        IF @ProductID IS NULL THROW 50001, 'Order not found.', 1;

        -- Dodawanie wytworzonych produktów do magazynu.
        -- MERGE jest tutaj na wszelki wypadek, aby zapobiec próbie
        -- robienia UPDATE, gdy brakuje produktu o danym ProductID w magazynie
        -- (nie powinno tak być, lecz w razie takiej sytuacji wstawiamy rekord manualnie)
        MERGE ProductsMagazine AS target
        USING (SELECT @ProductID AS PID) AS source
        ON (target.ProductID = source.PID)
        WHEN MATCHED THEN
            UPDATE SET Quantity = Quantity + @Quantity
        WHEN NOT MATCHED THEN
            INSERT (ProductID, Quantity, ResupplyThreshold) VALUES (@ProductID, @Quantity, 10);

        -- Finalizacja zamówienia
        UPDATE ProductionOrders
        SET 
            -- Do ustalenia, czy ID = 3 to zakończone, czy ID = 4
            StatusID = 4, 
            CompletionDate = GETDATE()
        WHERE ProductionOrderID = @ProductionOrderID;

        COMMIT TRANSACTION;
        PRINT 'Production completed. Products added to inventory.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Moduł zaopatrzenia --

CREATE TRIGGER trg_PartsOrders_UpdateStatusHistory
ON PartsOrders
AFTER INSERT, UPDATE
AS 
BEGIN
    SET NOCOUNT ON;

    -- Scenariusz A: zmieniamy już istniejący status
    IF UPDATE(StatusID) AND EXISTS(SELECT 1 FROM deleted)
    BEGIN
        UPDATE H
        SET EndDate = GETDATE()
        FROM PartsOrderStatusHistories AS H
        JOIN deleted AS D ON H.PartsOrderID = D.PartOrderID
        WHERE H.EndDate IS NULL;

        INSERT INTO PartsOrderStatusHistories (PartsOrderID, StatusID, BeginningDate, EndDate)
        SELECT I.PartOrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END

    -- Scenariusz B: dodajemy pierwszy status (wcześniej tu nie było nic)
    ELSE IF NOT EXISTS(SELECT 1 FROM deleted)
    BEGIN
        INSERT INTO PartsOrderStatusHistories (PartsOrderID, StatusID, BeginningDate, EndDate)
        SELECT I.PartOrderID, I.StatusID, GETDATE(), NULL
        FROM inserted I;
    END
END;
GO

CREATE TRIGGER trg_PartsOrders_PreventModifyingCompletedOrders
ON PartsOrders
INSTEAD OF UPDATE, DELETE
AS 
BEGIN
    SET NOCOUNT ON;

    -- Scenariusz A: PartsOrder jest zakończony, wtedy rzucamy wyjątek
    IF EXISTS (SELECT 1 FROM deleted WHERE CompletionDate IS NOT NULL)
    BEGIN
        RAISERROR ('Completed supply orders cannot be modified nor deleted.', 16, 1);
        RETURN;
    END

    -- Scenariusz B: możemy go edytować, nie jest zakończony, więc 
    -- musimy manualnie wykonać logikę, jaką przerwał trigger INSTEAD OF

    -- Scenariusz B.1: próba usunięcia rekordu
    IF EXISTS (SELECT 1 FROM deleted) AND NOT EXISTS (SELECT 1 FROM inserted)
    BEGIN
        DELETE FROM PartsOrders WHERE PartOrderID IN (SELECT PartOrderID FROM deleted);
    END

    -- Scenariusz B.2: próba modyfikacji rekordu
    ELSE IF EXISTS (SELECT 1 FROM inserted)
    BEGIN
        UPDATE PartsOrders
        SET SupplierID = I.SupplierID, StatusID = I.StatusID, OrderDate = I.OrderDate, CompletionDate = I.CompletionDate
        FROM PartsOrders O JOIN inserted I ON O.PartOrderID = I.PartOrderID;
    END
END;
GO

CREATE TRIGGER trg_PartsMagazine_CheckStockLevels_Alert
ON PartsMagazine
AFTER UPDATE
AS 
BEGIN
    SET NOCOUNT ON;

    -- Logujemy wszystkie części, których stan magazynowy spadł poniżej
    -- ResupplyThreshold po UPDATE na PartsMagazine
    INSERT INTO SystemLogs (Module, LogType, Message)
    SELECT
        'Supply',
        'Low Stock Alert',
        'Low inventory in PARTS stock. Part ID: ' + CAST(i.PartID AS VARCHAR) + 
        '. Currently: ' + CAST(i.Quantity AS VARCHAR) + 
        '. Threshold: ' + CAST(i.ResupplyThreshold AS VARCHAR)
    FROM inserted AS i
    JOIN deleted AS d ON i.PartID = d.PartID
    WHERE i.Quantity < i.ResupplyThreshold AND d.Quantity >= d.ResupplyThreshold;
END;
GO

CREATE PROCEDURE sp_OrderPartsFromSupplier
    @SupplierID INT,
    @PartsJSON NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NewOrderID INT;
    DECLARE @OrderItems TABLE (PartID INT, Quantity INT);

    -- Rozpakowujemy JSONa do tabeli `OrderItems`
    INSERT INTO @OrderItems (PartID, Quantity)
    SELECT PartID, Quantity
    FROM OPENJSON(@PartsJSON)
    WITH (PartID INT '$.PartID', Quantity INT '$.Quantity');

    BEGIN TRY

        -- Wszystko dzieje się w transakcji, aby zachować atomowość
        BEGIN TRANSACTION;

        -- Tworzymy zamówienie
        INSERT INTO PartsOrders (SupplierID, StatusID, OrderDate)
        VALUES (@SupplierID, 1, GETDATE());

        SET @NewOrderID = SCOPE_IDENTITY();

        -- Tworzymy rachunek (`PartsOrderDetails`) na podstawie ceny w `Parts`
        INSERT INTO PartsOrderDetails (PartOrderID, PartID, Quantity, UnitPrice, DiscountPercentage)
        SELECT @NewOrderID, i.PartID, i.Quantity, p.UnitPrice, 0
        FROM @OrderItems i
        JOIN Parts p ON i.PartID = p.PartID;

        COMMIT TRANSACTION;
        SELECT @NewOrderID AS CreatedSupplyOrderID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE PROCEDURE sp_ReceivePartsDelivery
    @PartOrderID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        -- Walidacja
        IF NOT EXISTS (SELECT 1 FROM PartsOrders WHERE PartOrderID = @PartOrderID)
            THROW 50001, 'Supply Order not found.', 1;

        IF EXISTS (SELECT 1 FROM PartsOrders WHERE PartOrderID = @PartOrderID AND CompletionDate IS NOT NULL)
            THROW 50002, 'This delivery has already been received.', 1;

        -- Aktualizacja zasobów magazynowych po przyjęciu zamówienia.
        -- Ponownie używamy MERGE, aby obsłużyć przypadek, gdzie danego produktu
        -- nie ma w relacji PartsMagazine (nie powinno się tak zdarzyć).
        MERGE PartsMagazine AS target
        USING (
            SELECT PartID, Quantity 
            FROM PartsOrderDetails 
            WHERE PartOrderID = @PartOrderID
        ) AS source
        ON (target.PartID = source.PartID)
        WHEN MATCHED THEN
            UPDATE SET target.Quantity = target.Quantity + source.Quantity
        WHEN NOT MATCHED THEN
            INSERT (PartID, Quantity, ResupplyThreshold)
            VALUES (source.PartID, source.Quantity, 10);

        -- Finalizujemy zamówienie
        UPDATE PartsOrders
        SET 
            StatusID = 4,
            CompletionDate = GETDATE()
        WHERE PartOrderID = @PartOrderID;

        COMMIT TRANSACTION;
        PRINT 'Delivery received. Parts inventory updated.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
