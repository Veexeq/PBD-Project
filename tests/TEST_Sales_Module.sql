USE u_wtrybus;
GO

SET NOCOUNT ON;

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

    IF EXISTS (SELECT 1 FROM Orders WHERE OrderID = @TestOrderID AND StatusID = 3 AND CompletionDate IS NOT NULL)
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
ROLLBACK TRANSACTION;
PRINT '=============================================================';
PRINT '   CLEANUP: Wszystkie zmiany cofnięte (Baza jest czysta)';
PRINT '=============================================================';
GO
