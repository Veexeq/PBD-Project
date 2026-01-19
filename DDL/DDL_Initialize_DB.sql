USE u_wtrybus;
GO

-- KROK 1: Tabele Słownikowe --

CREATE TABLE [Categories] (
    [CategoryID] INT PRIMARY KEY IDENTITY(1,1),
    [CategoryName] VARCHAR(100) NOT NULL UNIQUE
);
GO

CREATE TABLE [Materials] (
    [MaterialID] INT PRIMARY KEY IDENTITY(1,1),
    [MaterialName] VARCHAR(100) NOT NULL UNIQUE,
    [MaterialDescription] VARCHAR(300) NOT NULL
);  
GO

CREATE TABLE [Status] (
    [StatusID] INT PRIMARY KEY IDENTITY(1,1),
    [StatusName] VARCHAR(100) NOT NULL UNIQUE
);
GO

CREATE TABLE [Cities] (
    [CityID] INT PRIMARY KEY IDENTITY(1,1),
    [CityName] VARCHAR(100) NOT NULL UNIQUE
);
GO

/*
    Aby dokładniej zamodelować mini-świat, a także łatwiej móc
    zarządzać przydziałem pracowników do zadań, wprowadzamy podział na
    posady. Dzięki temu pracownicy wyłącznie wytwarzają produkty, lub 
    wyłącznie obsługują zamówienia, które nie potrzebują ich doprodukowania 
*/
CREATE TABLE [Occupations] (
    [OccupationID] INT PRIMARY KEY IDENTITY(1,1),
    [OccupationName] VARCHAR(100) NOT NULL UNIQUE
);
GO

-- KROK 2: Tabele Główne --

CREATE TABLE [Products] (
    [ProductID] INT PRIMARY KEY IDENTITY(1,1),
    [ProductName] VARCHAR(100) NOT NULL,
    -- Cena jednostkowa musi być większa, lub równa 0
    [UnitPrice] MONEY NOT NULL,     
    [Description] VARCHAR(300) NOT NULL,
    -- Produkt musi mieć kategorię
    [CategoryID] INT NOT NULL,
    -- Produkt domyślnie jest dostępny
    [IsAvailable] BIT NOT NULL DEFAULT 1,
    -- Czas produkcji jest w godzinach
    [ProductionTime] INT NOT NULL,
    -- Robocizna musi być większa, lub równa 0
    [LaborPrice] MONEY NOT NULL,

    CONSTRAINT [FK_Products_Categories] FOREIGN KEY ([CategoryID]) REFERENCES [Categories]([CategoryID]),
    CONSTRAINT [CK_Products_UnitPrice] CHECK ([UnitPrice] >= 0),
    CONSTRAINT [CK_Products_ProductionTime] CHECK ([ProductionTime] > 0),
    CONSTRAINT [CK_Products_LaborPrice] CHECK ([LaborPrice] >= 0)
);
GO

CREATE TABLE [Parts] (
    [PartID] INT PRIMARY KEY IDENTITY(1,1),
    [PartName] VARCHAR(100) NOT NULL,
    [PartDescription] VARCHAR(300) NOT NULL,
    -- Część musi mieć przypisany materiał
    [MaterialID] INT NOT NULL,
    -- Cena jednostkowa musi być większa, lub równa 0
    [UnitPrice] MONEY NOT NULL,

    CONSTRAINT [FK_Parts_Materials] FOREIGN KEY ([MaterialID]) REFERENCES [Materials]([MaterialID]),
    CONSTRAINT [CK_Parts_UnitPrice] CHECK ([UnitPrice] >= 0)
);
GO

CREATE TABLE [Customers] (
    [CustomerID] INT PRIMARY KEY IDENTITY(1,1),
    [Email] VARCHAR(100) NOT NULL,
    [Phone] VARCHAR(20) NOT NULL,
    -- Klient musi mieć przypisaną miejscowość
    [CityID] INT NOT NULL,
    [PostalCode] VARCHAR(20) NOT NULL,
    [Street] VARCHAR(100) NOT NULL,
    [BuildingNumber] VARCHAR(10) NOT NULL,

    CONSTRAINT [FK_Customers_Cities] FOREIGN KEY ([CityID]) REFERENCES [Cities]([CityID]),
    CONSTRAINT [CK_Customers_Phone_Format] CHECK (
        [Phone] NOT LIKE '%[^0-9+]%' AND [Phone] NOT LIKE '_%+%'
    )
);
GO

CREATE TABLE [Suppliers] (
    [SupplierID] INT PRIMARY KEY IDENTITY(1,1),
    [SupplierName] VARCHAR(100) NOT NULL,
    [Email] VARCHAR(100) NOT NULL,
    [Phone] VARCHAR(20) NOT NULL,
    -- NIP może być NULL dla małych dostawców. Jeśli dostawca ma NIP, to
    -- musi on się składać z 10 cyfr
    [NIP] VARCHAR(10) NULL,
    -- Każdy dostawca musi mieć przypisane miasto
    [CityID] INT NOT NULL,
    [PostalCode] VARCHAR(20) NOT NULL,
    [Street] VARCHAR(100) NOT NULL,
    [BuildingNumber] VARCHAR(10) NOT NULL,

    CONSTRAINT [FK_Suppliers_Cities] FOREIGN KEY ([CityID]) REFERENCES [Cities]([CityID]),
    CONSTRAINT [CK_Suppliers_NIP_Format] CHECK (
        [NIP] IS NULL OR (LEN([NIP]) = 10 AND [NIP] NOT LIKE '%[^0-9]%')
    ),
    CONSTRAINT [CK_Suppliers_Phone_Format] CHECK (
        [Phone] NOT LIKE '%[^0-9+]%' AND [Phone] NOT LIKE '_%+%'
    )
);
-- Indeks (specjalna tablica) przetrzymująca wszystkie numery NIP od Suppliers.
-- Stworzony po to, aby zapewnić unikalność wszystkich numerów NIP niebędących NULL
CREATE UNIQUE INDEX [UIX_Suppliers_NIP] ON [Suppliers]([NIP]) WHERE [NIP] IS NOT NULL;
GO

CREATE TABLE [Employees] (
    [EmployeeID] INT PRIMARY KEY IDENTITY(1,1),
    [FirstName] VARCHAR(100) NOT NULL,
    [LastName] VARCHAR(100) NOT NULL,
    [Email] VARCHAR(100) NOT NULL,
    [Phone] VARCHAR(20) NOT NULL,
    -- Każdy pracownik ma przypisaną posadę (pracownik produkcyjny, pakujący itp.)
    [OccupationID] INT NOT NULL,
    -- Rekurencyjny typ związku przełożony - podwładny. Nie każdy pracownik musi
    -- mieć szefa, stąd ten atrybut może być NULL
    [SupervisorID] INT NULL,
    -- Każdy pracownik musi mieć przypisane miasto
    [CityID] INT NOT NULL,
    [PostalCode] VARCHAR(100) NOT NULL,
    [Street] VARCHAR(100) NOT NULL,
    [BuildingNumber] VARCHAR(10) NOT NULL,
    -- Flaga definiująca, czy dany pracownik jest aktualnie zatrudniony, czy już
    -- nie pracuje w firmie (aby nie nadpisywać historii usuwaniem go)
    [IsActive] BIT NOT NULL DEFAULT 1,

    CONSTRAINT [FK_Employees_Occupations] FOREIGN KEY ([OccupationID]) REFERENCES [Occupations]([OccupationID]),
    CONSTRAINT [FK_Employees_Cities] FOREIGN KEY ([CityID]) REFERENCES [Cities]([CityID]),
    CONSTRAINT [FK_Employees_Supervisor] FOREIGN KEY ([SupervisorID]) REFERENCES [Employees]([EmployeeID]),
    CONSTRAINT [CK_Employees_Phone_Format] CHECK (
        [Phone] NOT LIKE '%[^0-9+]%' AND [Phone] NOT LIKE '_%+%'
    )
);
GO

-- KROK 3: Rozszerzenia Klientów i Magazyny --

CREATE TABLE [IndividualCustomers] (
    -- CustomerID jest jednocześnie PK i FK. Usunięcie rekordu klienta z
    -- Customers powinno skutkować usunięciem go i tutaj
    [CustomerID] INT PRIMARY KEY,
    [FirstName] VARCHAR(100) NOT NULL,
    [LastName] VARCHAR(100) NOT NULL,

    CONSTRAINT [FK_IndividualCustomers_Customers] FOREIGN KEY ([CustomerID])
        REFERENCES [Customers]([CustomerID]) ON DELETE CASCADE
);
GO

CREATE TABLE [CompanyCustomers] (
    -- CustomerID jest jednocześnie PK i FK. Usunięcie rekordu klienta z
    -- Customers powinno skutkować usunięciem go i tutaj
    [CustomerID] INT PRIMARY KEY,
    [CompanyName] VARCHAR(100) NOT NULL,
    [ContactPersonFirstName] VARCHAR(100) NOT NULL,
    [ContactPersonLastName] VARCHAR(100) NOT NULL,
    -- Firma musi posiadać unikalny NIP o formacie 10 cyfr
    [NIP] VARCHAR(10) NOT NULL UNIQUE,

    CONSTRAINT [FK_CompanyCustomers_Customers] FOREIGN KEY ([CustomerID]) 
        REFERENCES [Customers]([CustomerID]) ON DELETE CASCADE,
    CONSTRAINT [CK_CompanyCustomers_NIP_Format] CHECK (
        LEN([NIP]) = 10 AND [NIP] NOT LIKE '%[^0-9]%'
    )
);
GO

CREATE TABLE [ProductsMagazine] (
    -- ProductID jest jednocześnie PK i FK
    [ProductID] INT PRIMARY KEY,
    [Quantity] INT NOT NULL DEFAULT 0,
    -- Próg, poniżej którego spadek poinformuje o potrzebie 
    -- doprodukowania produktów na magazyn
    [ResupplyThreshold] INT NOT NULL DEFAULT 10,

    CONSTRAINT [FK_ProductsMagazine_Products] FOREIGN KEY ([ProductID]) REFERENCES [Products]([ProductID]),
    CONSTRAINT [CK_ProductsMagazine_Quantity] CHECK ([Quantity] >= 0)
);
GO

CREATE TABLE [PartsMagazine] (
    -- PartID jest jednocześnie PK i FK
    [PartID] INT PRIMARY KEY,
    [Quantity] INT NOT NULL DEFAULT 0,
    -- Próg, poniżej którego spadek poinformuje o potrzebie 
    -- dokupienia części na magazyn
    [ResupplyThreshold] INT NOT NULL DEFAULT 10,

    CONSTRAINT [FK_PartsMagazine_Products] FOREIGN KEY ([PartID]) REFERENCES [Parts]([PartID]),
    CONSTRAINT [CK_PartsMagazine_Quantity] CHECK ([Quantity] >= 0)
);
GO

CREATE TABLE [ProductRecipes] (
    -- ProductID i PartID tworzą dwuskładnikowy klucz główny (stąd
    -- brak NOT NULL w tym miejscu). Usunięcie produktu, bądź części, powinno
    -- usunąć też przepis z nią związany.
    [ProductID] INT,
    [PartID] INT,
    -- Liczność części wchodzących w skład produktu powinna być większa od 0
    [Quantity] INT NOT NULL,

    CONSTRAINT [PK_ProductRecipes] PRIMARY KEY ([ProductID], [PartID]),
    CONSTRAINT [FK_ProductRecipes_Products] FOREIGN KEY ([ProductID]) 
        REFERENCES [Products]([ProductID]) ON DELETE CASCADE,
    CONSTRAINT [FK_ProductRecipes_Part] FOREIGN KEY ([PartID])
        REFERENCES [Parts]([PartID]) ON DELETE CASCADE,
    CONSTRAINT [CK_ProductRecipes_Quantity] CHECK ([Quantity] > 0)
);
GO

-- KROK 4: Tabele Transakcyjne (Zamówienia, Produkcja) --

CREATE TABLE [Orders] (
    [OrderID] INT PRIMARY KEY IDENTITY(1,1),
    -- Każde zamówienie musi mieć przypisanego klienta, a także
    -- pracownika, który będzie pakował i wysyłał zamówienie (nie produkował,
    -- więc ten pracownik nie wpływa na moc przerobową) 
    [CustomerID] INT NOT NULL,
    [EmployeeID] INT NOT NULL,
    -- Trzymanie aktualnego statusu w zamówieniu bardzo poprawi wydajność oraz
    -- umożliwi realizowanie automatycznej historii statusów (trigger przy zmianie statusu w Orders)
    [StatusID] INT NOT NULL DEFAULT 1,
    -- Data złożenia zamówienia (domyślnie dzisiejsza)
    [OrderDate] DATETIME NOT NULL DEFAULT GETDATE(),
    -- Data oczekiwanego otrzymania zamówienia (wpisana przez klienta przy 
    -- składaniu go) oraz faktyczna data zamknięcia zamówienia (mogą być NULL)
    [ExpectedCompletionDate] DATETIME NULL,
    [CompletionDate] DATETIME NULL,

    CONSTRAINT [FK_Orders_Customers] FOREIGN KEY ([CustomerID]) REFERENCES [Customers]([CustomerID]),
    CONSTRAINT [FK_Orders_Employees] FOREIGN KEY ([EmployeeID]) REFERENCES [Employees]([EmployeeID]),
    CONSTRAINT [FK_Orders_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_Orders_OrderDate_EarlierThan_CompletionDate] CHECK (
        [CompletionDate] IS NULL OR [OrderDate] <= [CompletionDate]
    )
);
GO

CREATE TABLE [PartsOrders] (
    [PartOrderID] INT PRIMARY KEY IDENTITY(1,1),
    -- Każde zamówienie musi mieć przypisanego dostawcę
    [SupplierID] INT NOT NULL,
    -- Trzymanie aktualnego statusu w zamówieniu bardzo poprawi wydajność oraz
    -- umożliwi realizowanie automatycznej historii statusów (trigger przy zmianie statusu w PartsOrders)
    [StatusID] INT NOT NULL DEFAULT 1,
    -- Data złożenia zamówienia (domyślnie dzisiejsza)
    [OrderDate] DATETIME NOT NULL DEFAULT GETDATE(),
    -- Data otrzymania zamówienia, jest NULL do momentu jego przyjścia
    [CompletionDate] DATETIME NULL,

    CONSTRAINT [FK_PartsOrders_Suppliers] FOREIGN KEY ([SupplierID]) REFERENCES [Suppliers]([SupplierID]),
    CONSTRAINT [FK_PartsOrders_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_PartsOrders_OrderDate_EarlierThan_CompletionDate] CHECK (
        [CompletionDate] IS NULL OR [OrderDate] <= [CompletionDate]
    )
);
GO

/*
    Tabela ze zleceniami produkcji. Obejmuje zarówno zlecenia wymagające doprodukowania
    przedmiotów, jak i produkowanie ich "na zaś". Rekordy są jak wpisy na listę "TO-DO"
*/
CREATE TABLE [ProductionOrders] (
    [ProductionOrderID] INT PRIMARY KEY IDENTITY(1,1),
    -- AssignedEmployeeID to atrybut wskazujący na przydzielonego pracownika produkcyjnego.
    -- Może być NULL, jeśli firma nie przydzieliła jeszcze nikogo do zamówienia.
    [AssignedEmployeeID] INT NULL,
    -- Jedno zamówienie produkcyjne obejmuje wytwarzanie jednego przedmiotu
    [ProductID] INT NOT NULL,
    -- Trzymanie aktualnego statusu w zamówieniu bardzo poprawi wydajność oraz
    -- umożliwi realizowanie automatycznej historii statusów (trigger przy zmianie statusu w ProductionOrders)
    [StatusID] INT NOT NULL DEFAULT 1,
    [Quantity] INT NOT NULL,
    -- CreatedDate to data wpływu danego zamówienia (domyślnie dzisiejsza), BeginningDate 
    -- to data rozpoczęcia pracy nad zamówieniem a CompletionDate to data, gdy zamówienie zostało
    -- wyprodukowane w całości (może być NULL do tego momentu)
    [CreatedDate] DATETIME NOT NULL DEFAULT GETDATE(),
    [BeginningDate] DATETIME NULL,
    [CompletionDate] DATETIME NULL,

    CONSTRAINT [FK_ProductionOrders_Employees] FOREIGN KEY ([AssignedEmployeeID]) REFERENCES [Employees]([EmployeeID]),
    CONSTRAINT [FK_ProductionOrders_Products] FOREIGN KEY ([ProductID]) REFERENCES [Products]([ProductID]),
    CONSTRAINT [FK_ProductionOrders_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_ProductionOrders_Quantity] CHECK ([Quantity] > 0),
    CONSTRAINT [CK_ProductionOrders_BeginningDate_EarlierThan_CompletionDate] CHECK (
        [CompletionDate] IS NULL OR [BeginningDate] <= [CompletionDate]
    ),
    CONSTRAINT [CK_ProductionOrders_CreatedDate_EarlierThan_BeginningDate] CHECK (
        [CreatedDate] <= [BeginningDate]
    )
);
GO

-- KROK 5: Szczegóły Zamówień --

CREATE TABLE [OrderDetails] (
    -- OrderID i ProductID tworzą klucz główny, stąd nie ma tutaj NOT NULL.
    -- Są też z osobna kluczami obcymi. Usunięcie zamówienia powinno skutkować usunięciem
    -- jego szczegółów, natomiast usunięcie produktu powinno zostać zablokowane 
    -- (SQL Server domyślnie ma ustawione ON DELETE NO ACTION)
    [OrderID] INT,
    [ProductID] INT,
    -- Liczność zamówionego produktu musi być większa od 0
    [Quantity] INT NOT NULL,
    -- Cena zamówionego produktu musi być większa, lub równa 0
    [UnitPrice] MONEY NOT NULL,
    -- Jednostkowy rabat wyrażony w procentach (domyślnie 0)
    [DiscountPercentage] INT NOT NULL DEFAULT 0,

    CONSTRAINT [PK_OrderDetails] PRIMARY KEY ([OrderID], [ProductID]),
    CONSTRAINT [FK_OrderDetails_Orders] FOREIGN KEY ([OrderID]) 
        REFERENCES [Orders]([OrderID]) ON DELETE CASCADE,
    CONSTRAINT [FK_OrderDetails_Products] FOREIGN KEY ([ProductID]) REFERENCES [Products]([ProductID]),
    CONSTRAINT [CK_OrderDetails_Quantity] CHECK ([Quantity] > 0),
    CONSTRAINT [CK_OrderDetails_DiscountPercentage] CHECK (
        [DiscountPercentage] >= 0 AND [DiscountPercentage] <= 100
    ),
    CONSTRAINT [CK_OrderDetails_UnitPrice] CHECK ([UnitPrice] >= 0)
);
GO

CREATE TABLE [PartsOrderDetails] (
    -- PartOrderID i PartID tworzą klucz główny, stąd nie ma tutaj NOT NULL.
    -- Są też z osobna kluczami obcymi. Usunięcie zamówienia powinno skutkować usunięciem
    -- jego szczegółów, natomiast usunięcie części powinno zostać zablokowane 
    -- (SQL Server domyślnie ma ustawione ON DELETE NO ACTION)
    [PartOrderID] INT,
    [PartID] INT,
    -- Liczność zamówionej części musi być większa od 0
    [Quantity] INT NOT NULL,
    -- Cena zamówionej części musi być większa, lub równa 0
    [UnitPrice] MONEY NOT NULL,
    -- Jednostkowy rabat wyrażony w procentach (domyślnie 0)
    [DiscountPercentage] INT NOT NULL DEFAULT 0,

    CONSTRAINT [PK_PartsOrderDetails] PRIMARY KEY ([PartOrderID], [PartID]),
    CONSTRAINT [FK_PartsOrderDetails_PartsOrders] FOREIGN KEY ([PartOrderID]) 
        REFERENCES [PartsOrders]([PartOrderID]) ON DELETE CASCADE,
    CONSTRAINT [FK_PartsOrderDetails_Parts] FOREIGN KEY ([PartID]) REFERENCES [Parts]([PartID]),
    CONSTRAINT [CK_PartsOrderDetails_Quantity] CHECK ([Quantity] > 0),
    CONSTRAINT [CK_PartsOrderDetails_DiscountPercentage] CHECK (
        [DiscountPercentage] >= 0 AND [DiscountPercentage] <= 100
    ),
    CONSTRAINT [CK_PartsOrderDetails_UnitPrice] CHECK ([UnitPrice] >= 0)
);
GO

-- KROK 6: Historie Statusów --

CREATE TABLE [OrderStatusHistories] (
    [StatusHistoryID] INT PRIMARY KEY IDENTITY(1,1),
    -- Każdy wpis w historii statusów musi mieć przypisane konkretne zamówienie i status.
    -- Usunięcie zamówienia powinno skutkować usunięciem jego historii statusów
    [OrderID] INT NOT NULL,
    [StatusID] INT NOT NULL,
    -- BeginningDate (domyślnie dzisiejsza) i EndDate (może być NULL, np. dla ostatniego statusu)
    -- wyznaczają przedział czasu w którym zamówienie `OrderID` miało status `StatusID`
    [BeginningDate] DATETIME NOT NULL DEFAULT GETDATE(),
    [EndDate] DATETIME NULL,

    CONSTRAINT [FK_OrderStatusHistories_Orders] FOREIGN KEY ([OrderID]) 
        REFERENCES [Orders]([OrderID]) ON DELETE CASCADE,
    CONSTRAINT [FK_OrderStatusHistories_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_OrderStatusHistories_BeginningDate_EarlierThan_EndDate] CHECK (
        [EndDate] IS NULL OR [BeginningDate] <= [EndDate]
    )
);
GO

CREATE TABLE [PartsOrderStatusHistories] (
    [StatusHistoryID] INT PRIMARY KEY IDENTITY(1,1),
    -- Każdy wpis w historii statusów musi mieć przypisane konkretne zamówienie i status.
    -- Usunięcie zamówienia powinno skutkować usunięciem jego historii statusów
    [PartsOrderID] INT NOT NULL,
    [StatusID] INT NOT NULL,
    -- BeginningDate (domyślnie dzisiejsza) i EndDate (może być NULL, np. dla ostatniego statusu)
    -- wyznaczają przedział czasu w którym zamówienie `PartsOrderID` miało status `StatusID`
    [BeginningDate] DATETIME NOT NULL DEFAULT GETDATE(),
    [EndDate] DATETIME NULL,

    CONSTRAINT [FK_PartsOrderStatusHistories_Orders] FOREIGN KEY ([PartsOrderID]) 
        REFERENCES [PartsOrders]([PartOrderID]) ON DELETE CASCADE,
    CONSTRAINT [FK_PartsOrderStatusHistories_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_PartsOrderStatusHistories_BeginningDate_EarlierThan_EndDate] CHECK (
        [EndDate] IS NULL OR [BeginningDate] <= [EndDate]
    )
);
GO

CREATE TABLE [ProductionOrderStatusHistories] (
    [StatusHistoryID] INT PRIMARY KEY IDENTITY(1,1),
    -- Każdy wpis w historii statusów musi mieć przypisane konkretne zamówienie i status.
    -- Usunięcie zamówienia powinno skutkować usunięciem jego historii statusów
    [ProductionOrderID] INT NOT NULL,
    [StatusID] INT NOT NULL,
    -- BeginningDate (domyślnie dzisiejsza) i EndDate (może być NULL, np. dla ostatniego statusu)
    -- wyznaczają przedział czasu w którym zamówienie `ProductionOrderID` miało status `StatusID`
    [BeginningDate] DATETIME NOT NULL DEFAULT GETDATE(),
    [EndDate] DATETIME NULL,

    CONSTRAINT [FK_ProductionOrderStatusHistories_ProductionOrders] FOREIGN KEY ([ProductionOrderID]) 
        REFERENCES [ProductionOrders]([ProductionOrderID]) ON DELETE CASCADE,
    CONSTRAINT [FK_ProductionOrderStatusHistories_Status] FOREIGN KEY ([StatusID]) REFERENCES [Status]([StatusID]),
    CONSTRAINT [CK_ProductionOrderStatusHistories_BeginningDate_EarlierThan_EndDate] CHECK (
        [EndDate] IS NULL OR [BeginningDate] <= [EndDate]
    )
);
GO

-- KROK 7: Logi Systemowe -- 

/*
    Relacja trzymająca wszystkie komunikaty ostrzegawcze wystosowane przez procedury,
    triggery itp., gdyż PRINT jest nieprofesjonalny i nie jest nigdzie zapisywany. 
*/
CREATE TABLE [SystemLogs] (
    [LogID] INT PRIMARY KEY IDENTITY(1,1),
    [LogDate] DATETIME NOT NULL DEFAULT GETDATE(),
    -- Np. 'Production', 'Sales', 'Warehouse'
    [Module] VARCHAR(50) NOT NULL,
    -- Np. 'Low Stock Alert', 'Error'
    [LogType] VARCHAR(50) NOT NULL, 
    -- Treść komunikatu, np. "Brakuje części X do zamówienia Y"
    [Message] VARCHAR(500) NOT NULL
);
GO
