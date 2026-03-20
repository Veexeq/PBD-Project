USE u_wtrybus;
GO
SET NOCOUNT ON;
PRINT '=============================================================';
PRINT '   UNIT TESTS: PRODUCTION MODULE';
PRINT '=============================================================';

BEGIN TRANSACTION; 

BEGIN TRY
    -- 1. SETUP DANYCH
    DECLARE @ProdID INT, @PartID INT, @EmpID INT;
    
    -- Pracownik
    INSERT INTO Employees (FirstName, LastName, Email, Phone, OccupationID, CityID, PostalCode, Street, BuildingNumber)
    VALUES ('Bob', 'Builder', 'bob@test.pl', '000', 1, 1, '00', 'St', '1');
    SET @EmpID = SCOPE_IDENTITY();

    -- Materiał i Część (Tworzymy "Nogę testową")
    INSERT INTO Parts (PartName, PartDescription, MaterialID, UnitPrice) VALUES ('Test Leg', 'Desc', 1, 10.00);
    SET @PartID = SCOPE_IDENTITY();
    
    -- Dajemy na stan 10 nóg
    INSERT INTO PartsMagazine (PartID, Quantity, ResupplyThreshold) VALUES (@PartID, 10, 5);

    -- Produkt (Stół = 4 nogi)
    INSERT INTO Products (ProductName, UnitPrice, Description, CategoryID, ProductionTime, LaborPrice) 
    VALUES ('Test Table', 200, 'Desc', 1, 2, 50);
    SET @ProdID = SCOPE_IDENTITY();

    -- Przepis
    INSERT INTO ProductRecipes (ProductID, PartID, Quantity) VALUES (@ProdID, @PartID, 4);

    PRINT 'SETUP: Created Product ID ' + CAST(@ProdID AS VARCHAR) + ' needing 4x Part ID ' + CAST(@PartID AS VARCHAR);

    -- 2. TEST KALKULATORÓW
    DECLARE @MatCost MONEY = dbo.f_CalculateMaterialCostOfProduct(@ProdID); -- 4 * 10 = 40
    IF @MatCost = 40.00 PRINT 'COST TEST 1 PASSED'; ELSE PRINT 'COST TEST 1 FAILED';

    DECLARE @TotalCost MONEY = dbo.f_CalculateProductionCostOfProduct(@ProdID); -- 40 + 50 (Labor) = 90
    IF @TotalCost = 90.00 PRINT 'COST TEST 2 PASSED'; ELSE PRINT 'COST TEST 2 FAILED';

    -- 3. TEST PROCESU
    -- A. Create Order (1 sztuka = potrzeba 4 nogi. Mamy 10. Jest OK.)
    DECLARE @OrderID INT;
    EXEC sp_CreateProductionOrder @ProductID = @ProdID, @Quantity = 1;
    SET @OrderID = IDENT_CURRENT('ProductionOrders');
    PRINT 'Created Order ID: ' + CAST(@OrderID AS VARCHAR);

    -- B. Start Production
    EXEC sp_StartProduction @ProductionOrderID = @OrderID, @EmployeeID = @EmpID;
    
    -- Sprawdzamy, czy zabrało części (miało 10, zabrało 4, ma być 6)
    DECLARE @PartsLeft INT; SELECT @PartsLeft = Quantity FROM PartsMagazine WHERE PartID = @PartID;
    IF @PartsLeft = 6 PRINT 'PARTS CONSUMED PASSED'; ELSE PRINT 'PARTS CONSUMED FAILED';

    -- Sprawdzamy czy pracownik jest zajęty
    IF dbo.f_IsEmployeeAvailable(@EmpID) = 0 PRINT 'EMPLOYEE BUSY STATUS PASSED'; ELSE PRINT 'EMPLOYEE BUSY STATUS FAILED';

    -- C. Complete Production
    EXEC sp_CompleteProduction @ProductionOrderID = @OrderID;

    -- Sprawdzamy czy przybył produkt (było 0, ma być 1)
    DECLARE @ProdStock INT; SELECT @ProdStock = Quantity FROM ProductsMagazine WHERE ProductID = @ProdID;
    IF @ProdStock = 1 PRINT 'PRODUCT STOCKUP PASSED'; ELSE PRINT 'PRODUCT STOCKUP FAILED';

    -- D. Test Blokady
    BEGIN TRY
        UPDATE ProductionOrders SET Quantity = 999 WHERE ProductionOrderID = @OrderID;
        PRINT 'LOCK FAILED';
    END TRY
    BEGIN CATCH
        PRINT 'LOCK PASSED (Error: ' + ERROR_MESSAGE() + ')';
    END CATCH

END TRY
BEGIN CATCH
    PRINT '❌ CRITICAL ERROR: ' + ERROR_MESSAGE();
END CATCH

ROLLBACK TRANSACTION; -- Cleanup
PRINT '=============================================================';

PRINT '=============================================================';
PRINT '   TESTS: SALES MODULE';
PRINT '=============================================================';

-- Rozpoczynamy transakcję testową
-- Wszystko co zrobimy poniżej, zostanie cofnięte na samym końcu
BEGIN TRANSACTION;

BEGIN TRY
    ---------------------------------------------------------------------------
    -- SETUP: Przygotowanie danych testowych (Makiety)
    ---------------------------------------------------------------------------
    DECLARE @TestCustID INT, @TestEmpID INT, @TestProdID INT, @TestOrderID INT;
    DECLARE @InitialStock INT = 20;
    DECLARE @OrderQty INT = 5;

    -- Tworzymy tymczasowego Klienta
    INSERT INTO Customers (Email, Phone, CityID, PostalCode, Street, BuildingNumber)
    VALUES ('unit@test.pl', '000000000', 1, '00', 'Unit', '1');
    SET @TestCustID = SCOPE_IDENTITY();

    -- Tworzymy tymczasowy Produkt
    INSERT INTO Products (ProductName, UnitPrice, Description, CategoryID, IsAvailable, ProductionTime, LaborPrice)
    VALUES ('UNIT TEST PRODUCT', 100.00, 'Test', 1, 1, 1, 10);
    SET @TestProdID = SCOPE_IDENTITY();

    -- Dajemy mu stan magazynowy
    INSERT INTO ProductsMagazine (ProductID, Quantity, ResupplyThreshold)
    VALUES (@TestProdID, @InitialStock, 5);

    PRINT 'SETUP: Utworzono środowisko testowe (Produkt ID: ' + CAST(@TestProdID AS VARCHAR) + ', Klient ID: ' + CAST(@TestCustID AS VARCHAR) + ')';
    PRINT '-------------------------------------------------------------';

    ---------------------------------------------------------------------------
    -- TEST 1: f_CheckProductAvailability
    -- Sprawdzamy, czy funkcja poprawnie widzi stan 20
    ---------------------------------------------------------------------------
    DECLARE @QtyCheck INT = dbo.f_CheckProductAvailability(@TestProdID);
    
    IF @QtyCheck = @InitialStock
        PRINT 'TEST 1 PASSED: Funkcja dostępności zwraca poprawny stan (' + CAST(@QtyCheck AS VARCHAR) + ').';
    ELSE
        PRINT 'TEST 1 FAILED: Oczekiwano ' + CAST(@InitialStock AS VARCHAR) + ', otrzymano ' + CAST(@QtyCheck AS VARCHAR);

    ---------------------------------------------------------------------------
    -- TEST 2: sp_PlaceClientOrder (Happy Path)
    -- Składamy poprawne zamówienie
    ---------------------------------------------------------------------------
    DECLARE @JsonPayload NVARCHAR(MAX) = '[{"ProductID": ' + CAST(@TestProdID AS VARCHAR) + ', "Quantity": ' + CAST(@OrderQty AS VARCHAR) + '}]';
    
    -- Wykonujemy procedurę
    EXEC sp_PlaceClientOrder @CustomerID = @TestCustID, @EmployeeID = 1, @ProductsJSON = @JsonPayload;
    
    -- Pobieramy ID utworzonego zamówienia
    SET @TestOrderID = IDENT_CURRENT('Orders');

    -- Sprawdzenia (Assertions)
    IF EXISTS (SELECT 1 FROM Orders WHERE OrderID = @TestOrderID AND StatusID = 1)
        PRINT 'TEST 2 PASSED: Zamówienie utworzone ze statusem "Nowe".';
    ELSE
        PRINT 'TEST 2 FAILED: Zamówienie nie powstało lub ma zły status.';

    ---------------------------------------------------------------------------
    -- TEST 3: f_CalculateOrderValue
    -- Sprawdzamy czy wartość zamówienia to 5 * 100.00 = 500.00
    ---------------------------------------------------------------------------
    DECLARE @OrderVal MONEY = dbo.f_CalculateOrderValue(@TestOrderID);
    
    IF @OrderVal = 500.00
        PRINT 'TEST 3 PASSED: Wartość zamówienia poprawna (500.00).';
    ELSE
        PRINT 'TEST 3 FAILED: Oczekiwano 500.00, otrzymano ' + CAST(@OrderVal AS VARCHAR);

    ---------------------------------------------------------------------------
    -- TEST 4: sp_ProcessOrderShipment
    -- Wysyłamy zamówienie i sprawdzamy zejście ze stanu
    ---------------------------------------------------------------------------
    EXEC sp_ProcessOrderShipment @OrderID = @TestOrderID;

    DECLARE @StockAfterShip INT;
    SELECT @StockAfterShip = Quantity FROM ProductsMagazine WHERE ProductID = @TestProdID;

    IF @StockAfterShip = (@InitialStock - @OrderQty)
        PRINT 'TEST 4A PASSED: Stan magazynowy zaktualizowany (Jest: ' + CAST(@StockAfterShip AS VARCHAR) + ').';
    ELSE
        PRINT 'TEST 4A FAILED: Oczekiwano stanu 15, jest ' + CAST(@StockAfterShip AS VARCHAR);

    IF EXISTS (SELECT 1 FROM Orders WHERE OrderID = @TestOrderID AND StatusID = 5 AND CompletionDate IS NOT NULL)
        PRINT 'TEST 4B PASSED: Status zamówienia zmieniony na "Wysłane".';
    ELSE
        PRINT 'TEST 4B FAILED: Status nie został zaktualizowany.';

    ---------------------------------------------------------------------------
    -- TEST 5: Trigger Blokady Edycji
    -- Próbujemy zmienić pracownika w zamkniętym zamówieniu. Powinno rzucić błąd.
    ---------------------------------------------------------------------------
    BEGIN TRY
        UPDATE Orders SET EmployeeID = 999 WHERE OrderID = @TestOrderID;
        PRINT 'TEST 5 FAILED: Trigger nie zablokował edycji!';
    END TRY
    BEGIN CATCH
        PRINT 'TEST 5 PASSED: Trigger poprawnie zablokował edycję (Błąd: ' + ERROR_MESSAGE() + ')';
    END CATCH

    ---------------------------------------------------------------------------
    -- TEST 6: Test SystemLogs (Low Stock)
    -- Próbujemy zamówić 1000 sztuk (czegoś czego nie ma), żeby sprawdzić logi
    ---------------------------------------------------------------------------
    DECLARE @HugeJson NVARCHAR(MAX) = '[{"ProductID": ' + CAST(@TestProdID AS VARCHAR) + ', "Quantity": 1000}]';
    
    EXEC sp_PlaceClientOrder @CustomerID = @TestCustID, @EmployeeID = 1, @ProductsJSON = @HugeJson;
    
    IF EXISTS (SELECT 1 FROM SystemLogs WHERE Message LIKE '%Low Stock Alert%' AND Message LIKE '%' + CAST(@TestProdID AS VARCHAR) + '%')
        PRINT 'TEST 6 PASSED: Alert o braku towaru zapisany w logach.';
    ELSE
        PRINT 'TEST 6 FAILED: Brak wpisu w SystemLogs.';

END TRY
BEGIN CATCH
    PRINT 'CRITICAL ERROR IN TESTS: ' + ERROR_MESSAGE();
END CATCH

---------------------------------------------------------------------------
-- TEARDOWN: Sprzątanie
---------------------------------------------------------------------------
IF @@TRANCOUNT > 0
    ROLLBACK TRANSACTION;
PRINT '=============================================================';
PRINT '   CLEANUP: Wszystkie zmiany cofnięte (Baza jest czysta)';
PRINT '=============================================================';
GO

PRINT '=============================================================';
PRINT '   UNIT TESTS: SUPPLY MODULE';
PRINT '=============================================================';

BEGIN TRANSACTION;

BEGIN TRY
    -- 1. SETUP
    DECLARE @SuppID INT, @PartID INT, @SupplyOrderID INT;

    -- Dostawca
    INSERT INTO Suppliers (SupplierName, Email, Phone, CityID, PostalCode, Street, BuildingNumber)
    VALUES ('Mega Parts Ltd', 'supply@test.com', '123', 1, '00', 'Ind', '1');
    SET @SuppID = SCOPE_IDENTITY();

    -- Część (Startujemy z zerowym stanem w magazynie, żeby sprawdzić czy INSERT zadziała)
    INSERT INTO Parts (PartName, PartDescription, MaterialID, UnitPrice) 
    VALUES ('Engine V8', 'Test', 1, 500.00);
    SET @PartID = SCOPE_IDENTITY();

    PRINT 'SETUP: Created Supplier ID ' + CAST(@SuppID AS VARCHAR) + ' and Part ID ' + CAST(@PartID AS VARCHAR);

    -- 2. TEST PROCESU
    
    -- A. Zamawiamy 10 silników
    DECLARE @Json NVARCHAR(MAX) = '[{"PartID": ' + CAST(@PartID AS VARCHAR) + ', "Quantity": 10}]';
    EXEC sp_OrderPartsFromSupplier @SupplierID = @SuppID, @PartsJSON = @Json;
    SET @SupplyOrderID = IDENT_CURRENT('PartsOrders');
    
    IF EXISTS(SELECT 1 FROM PartsOrders WHERE PartOrderID = @SupplyOrderID AND StatusID = 1)
        PRINT 'ORDER CREATED PASSED'; 
    ELSE 
        PRINT 'ORDER CREATED FAILED';

    -- B. Przyjmujemy dostawę
    EXEC sp_ReceivePartsDelivery @PartOrderID = @SupplyOrderID;

    -- C. Sprawdzamy stan magazynu (Powinno być 10, mimo że wcześniej rekordu nie było)
    DECLARE @Stock INT; SELECT @Stock = Quantity FROM PartsMagazine WHERE PartID = @PartID;
    
    IF @Stock = 10 
        PRINT 'RESTOCK (INSERT/UPDATE) PASSED'; 
    ELSE 
        PRINT 'RESTOCK FAILED (Stock: ' + ISNULL(CAST(@Stock AS VARCHAR), 'NULL') + ')';

    -- D. Sprawdzamy status
    IF EXISTS(SELECT 1 FROM PartsOrders WHERE PartOrderID = @SupplyOrderID AND CompletionDate IS NOT NULL)
        PRINT 'STATUS UPDATE PASSED';
    ELSE
        PRINT 'STATUS UPDATE FAILED';

    -- E. Test Blokady
    BEGIN TRY
        UPDATE PartsOrders SET SupplierID = 999 WHERE PartOrderID = @SupplyOrderID;
        PRINT 'LOCK FAILED';
    END TRY
    BEGIN CATCH
        PRINT 'LOCK PASSED (Error: ' + ERROR_MESSAGE() + ')';
    END CATCH

END TRY
BEGIN CATCH
    PRINT 'CRITICAL ERROR: ' + ERROR_MESSAGE();
END CATCH

IF @@TRANCOUNT > 0
    ROLLBACK TRANSACTION;
PRINT '=============================================================';
