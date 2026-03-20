import random
from faker import Faker
from datetime import datetime, timedelta

# Konfiguracja
fake = Faker('pl_PL')
OUTPUT_FILE = 'seed_data.sql'
DB_NAME = 'u_wtrybus'

# Liczniki (ile danych wygenerować)
NUM_CATEGORIES = 5
NUM_MATERIALS = 5
NUM_CITIES = 10
NUM_OCCUPATIONS = 5
NUM_PRODUCTS = 20
NUM_PARTS = 30
NUM_SUPPLIERS = 5
NUM_EMPLOYEES = 10
NUM_CUSTOMERS = 30  # Zostanie podzielone na Individual i Company
NUM_ORDERS = 50
NUM_PARTS_ORDERS = 10
NUM_PRODUCTION_ORDERS = 20

def clean_phone(phone):
    """Czyści numer telefonu do formatu akceptowanego przez CONSTRAINT (tylko cyfry i +)"""
    return phone.replace(' ', '').replace('-', '').replace('(', '').replace(')', '')

def escape(text):
    """Zabezpiecza apostrofy w SQL"""
    return str(text).replace("'", "''")

def rnd_money(min_val, max_val):
    return round(random.uniform(min_val, max_val), 2)

sql_statements = []

# Nagłówek
sql_statements.append(f"USE {DB_NAME};")
sql_statements.append("GO")
sql_statements.append("-- Wyłączamy sprawdzanie kluczy obcych na czas insertów dla wydajności (opcjonalne, ale bezpieczne przy dużej ilości danych)")
sql_statements.append("EXEC sp_msforeachtable \"ALTER TABLE ? NOCHECK CONSTRAINT all\";")
sql_statements.append("GO")

# ==========================================
# 1. TABELE SŁOWNIKOWE
# ==========================================
sql_statements.append("-- 1. SŁOWNIKI")

# Status (Sztywno zdefiniowane, bo logika biznesowa na nich polega)
statuses = ['Nowe', 'W realizacji', 'Wysłane', 'Zakończone', 'Anulowane']
for status in statuses:
    sql_statements.append(f"INSERT INTO [Status] (StatusName) VALUES ('{status}');")

# Categories
categories = ['Biurka', 'Krzesła', 'Akcesoria', 'Szafy', 'Gaming']
for cat in categories:
    sql_statements.append(f"INSERT INTO [Categories] (CategoryName) VALUES ('{cat}');")

# Materials
materials = ['Drewno Dębowe', 'Stal Nierdzewna', 'Plastik ABS', 'Skóra Ekologiczna', 'Aluminium']
for mat in materials:
    desc = escape(fake.sentence())
    sql_statements.append(f"INSERT INTO [Materials] (MaterialName, MaterialDescription) VALUES ('{mat}', '{desc}');")

# Cities
cities = set()
while len(cities) < NUM_CITIES:
    cities.add(fake.city())
cities = list(cities)
for city in cities:
    sql_statements.append(f"INSERT INTO [Cities] (CityName) VALUES ('{escape(city)}');")

# Occupations
occupations = ['Kierownik', 'Sprzedawca', 'Magazynier', 'Monter', 'Logistyk']
for occ in occupations:
    sql_statements.append(f"INSERT INTO [Occupations] (OccupationName) VALUES ('{occ}');")

# ==========================================
# 2. TABELE GŁÓWNE
# ==========================================
sql_statements.append("-- 2. TABELE GŁÓWNE")

# Products
# Zakładamy ID od 1 do NUM_PRODUCTS
product_ids = list(range(1, NUM_PRODUCTS + 1))
for _ in range(NUM_PRODUCTS):
    name = escape(fake.word().capitalize() + " " + fake.word().capitalize())
    price = rnd_money(50, 2000)
    desc = escape(fake.text(max_nb_chars=100))
    cat_id = random.randint(1, len(categories))
    prod_time = random.randint(1, 48)
    labor = rnd_money(10, 500)
    sql_statements.append(
        f"INSERT INTO [Products] (ProductName, UnitPrice, Description, CategoryID, IsAvailable, ProductionTime, LaborPrice) "
        f"VALUES ('{name}', {price}, '{desc}', {cat_id}, 1, {prod_time}, {labor});"
    )

# Parts
# Zakładamy ID od 1 do NUM_PARTS
part_ids = list(range(1, NUM_PARTS + 1))
for _ in range(NUM_PARTS):
    name = escape(fake.word().capitalize() + " techniczny")
    desc = escape(fake.sentence())
    mat_id = random.randint(1, len(materials))
    price = rnd_money(5, 300)
    sql_statements.append(
        f"INSERT INTO [Parts] (PartName, PartDescription, MaterialID, UnitPrice) "
        f"VALUES ('{name}', '{desc}', {mat_id}, {price});"
    )

# Customers (Podział na Individual i Company)
# Zakładamy ID od 1 do NUM_CUSTOMERS
customer_ids = list(range(1, NUM_CUSTOMERS + 1))
individual_ids = customer_ids[:NUM_CUSTOMERS//2]
company_ids = customer_ids[NUM_CUSTOMERS//2:]

for _ in range(NUM_CUSTOMERS):
    email = fake.email()
    phone = clean_phone(fake.phone_number())[:15] # Limit length
    city_id = random.randint(1, NUM_CITIES)
    post = fake.postcode()
    street = escape(fake.street_name())
    build = fake.building_number()
    sql_statements.append(
        f"INSERT INTO [Customers] (Email, Phone, CityID, PostalCode, Street, BuildingNumber) "
        f"VALUES ('{email}', '{phone}', {city_id}, '{post}', '{street}', '{build}');"
    )

# Suppliers
supplier_ids = list(range(1, NUM_SUPPLIERS + 1))
for _ in range(NUM_SUPPLIERS):
    name = escape(fake.company())
    email = fake.company_email()
    phone = clean_phone(fake.phone_number())[:15]
    nip = fake.nip()
    city_id = random.randint(1, NUM_CITIES)
    post = fake.postcode()
    street = escape(fake.street_name())
    build = fake.building_number()
    sql_statements.append(
        f"INSERT INTO [Suppliers] (SupplierName, Email, Phone, NIP, CityID, PostalCode, Street, BuildingNumber) "
        f"VALUES ('{name}', '{email}', '{phone}', '{nip}', {city_id}, '{post}', '{street}', '{build}');"
    )

# Employees
# ID 1 = Szef (SupervisorID NULL), reszta ma szefa ID 1
employee_ids = list(range(1, NUM_EMPLOYEES + 1))
for i in range(1, NUM_EMPLOYEES + 1):
    first = escape(fake.first_name())
    last = escape(fake.last_name())
    email = f"{first}.{last}@firma.pl".lower()
    phone = clean_phone(fake.phone_number())[:15]
    occ_id = random.randint(1, len(occupations))
    city_id = random.randint(1, NUM_CITIES)
    post = fake.postcode()
    street = escape(fake.street_name())
    build = fake.building_number()
    
    # Pierwszy pracownik to szef (SupervisorID = NULL)
    if i == 1:
        supervisor_val = "NULL"
    else:
        supervisor_val = "1"

    sql_statements.append(
        f"INSERT INTO [Employees] (FirstName, LastName, Email, Phone, OccupationID, SupervisorID, CityID, PostalCode, Street, BuildingNumber, IsActive) "
        f"VALUES ('{first}', '{last}', '{email}', '{phone}', {occ_id}, {supervisor_val}, {city_id}, '{post}', '{street}', '{build}', 1);"
    )

# ==========================================
# 3. ROZSZERZENIA
# ==========================================
sql_statements.append("-- 3. ROZSZERZENIA")

# IndividualCustomers
for cust_id in individual_ids:
    first = escape(fake.first_name())
    last = escape(fake.last_name())
    sql_statements.append(
        f"INSERT INTO [IndividualCustomers] (CustomerID, FirstName, LastName) VALUES ({cust_id}, '{first}', '{last}');"
    )

# CompanyCustomers
for cust_id in company_ids:
    comp_name = escape(fake.company())
    first = escape(fake.first_name())
    last = escape(fake.last_name())
    nip = fake.nip()
    sql_statements.append(
        f"INSERT INTO [CompanyCustomers] (CustomerID, CompanyName, ContactPersonFirstName, ContactPersonLastName, NIP) "
        f"VALUES ({cust_id}, '{comp_name}', '{first}', '{last}', '{nip}');"
    )

# Magazines & Recipes
# ProductsMagazine
for pid in product_ids:
    qty = random.randint(0, 50)
    thresh = random.randint(5, 15)
    sql_statements.append(
        f"INSERT INTO [ProductsMagazine] (ProductID, Quantity, ResupplyThreshold) VALUES ({pid}, {qty}, {thresh});"
    )

# PartsMagazine
for pid in part_ids:
    qty = random.randint(0, 200)
    thresh = random.randint(20, 50)
    sql_statements.append(
        f"INSERT INTO [PartsMagazine] (PartID, Quantity, ResupplyThreshold) VALUES ({pid}, {qty}, {thresh});"
    )

# ProductRecipes (Every product gets 2-5 random parts)
for pid in product_ids:
    num_parts = random.randint(2, 5)
    chosen_parts = random.sample(part_ids, num_parts)
    for partid in chosen_parts:
        qty = random.randint(1, 10)
        sql_statements.append(
            f"INSERT INTO [ProductRecipes] (ProductID, PartID, Quantity) VALUES ({pid}, {partid}, {qty});"
        )

# ==========================================
# 4. TRANSAKCJE
# ==========================================
sql_statements.append("-- 4. TRANSAKCJE")

# Orders
order_ids = list(range(1, NUM_ORDERS + 1))
for _ in range(NUM_ORDERS):
    cust_id = random.choice(customer_ids)
    emp_id = random.choice(employee_ids)
    status_id = random.randint(1, len(statuses))
    
    date_start = fake.date_this_year()
    expected_date = date_start + timedelta(days=random.randint(3, 14))
    
    # Jeśli status to Zakończone (4) lub Wysłane (3), musi być CompletionDate
    if status_id >= 3:
        completion_date = f"'{expected_date}'"
    else:
        completion_date = "NULL"

    sql_statements.append(
        f"INSERT INTO [Orders] (CustomerID, EmployeeID, StatusID, OrderDate, ExpectedCompletionDate, CompletionDate) "
        f"VALUES ({cust_id}, {emp_id}, {status_id}, '{date_start}', '{expected_date}', {completion_date});"
    )

# PartsOrders
part_order_ids = list(range(1, NUM_PARTS_ORDERS + 1))
for _ in range(NUM_PARTS_ORDERS):
    supp_id = random.choice(supplier_ids)
    status_id = random.randint(1, len(statuses))
    date_start = fake.date_this_year()
    
    if status_id >= 3:
        completion_date = f"'{date_start + timedelta(days=5)}'"
    else:
        completion_date = "NULL"
        
    sql_statements.append(
        f"INSERT INTO [PartsOrders] (SupplierID, StatusID, OrderDate, CompletionDate) "
        f"VALUES ({supp_id}, {status_id}, '{date_start}', {completion_date});"
    )

# ProductionOrders
production_ids = list(range(1, NUM_PRODUCTION_ORDERS + 1))
for _ in range(NUM_PRODUCTION_ORDERS):
    emp_id = random.choice(employee_ids)
    prod_id = random.choice(product_ids)
    status_id = random.randint(1, len(statuses))
    qty = random.randint(1, 10)
    created_date = fake.date_this_year()
    
    # Logika dat
    begin_date = "NULL"
    end_date = "NULL"
    
    if status_id >= 2: # W realizacji
        d_start = created_date + timedelta(days=1)
        begin_date = f"'{d_start}'"
        if status_id >= 4: # Zakończone
             end_date = f"'{d_start + timedelta(days=2)}'"

    sql_statements.append(
        f"INSERT INTO [ProductionOrders] (AssignedEmployeeID, ProductID, StatusID, Quantity, CreatedDate, BeginningDate, CompletionDate) "
        f"VALUES ({emp_id}, {prod_id}, {status_id}, {qty}, '{created_date}', {begin_date}, {end_date});"
    )

# ==========================================
# 5. SZCZEGÓŁY
# ==========================================
sql_statements.append("-- 5. SZCZEGÓŁY ZAMÓWIEŃ")

# OrderDetails
for oid in order_ids:
    # Każde zamówienie ma 1-3 produkty
    num_items = random.randint(1, 3)
    chosen_products = random.sample(product_ids, num_items)
    for pid in chosen_products:
        qty = random.randint(1, 5)
        price = rnd_money(100, 2000) # Cena historyczna
        disc = random.choice([0, 0, 0, 5, 10, 20])
        sql_statements.append(
            f"INSERT INTO [OrderDetails] (OrderID, ProductID, Quantity, UnitPrice, DiscountPercentage) "
            f"VALUES ({oid}, {pid}, {qty}, {price}, {disc});"
        )

# PartsOrderDetails
for poid in part_order_ids:
    num_items = random.randint(1, 5)
    chosen_parts = random.sample(part_ids, num_items)
    for pid in chosen_parts:
        qty = random.randint(10, 100)
        price = rnd_money(1, 50)
        disc = random.choice([0, 0, 5])
        sql_statements.append(
            f"INSERT INTO [PartsOrderDetails] (PartOrderID, PartID, Quantity, UnitPrice, DiscountPercentage) "
            f"VALUES ({poid}, {pid}, {qty}, {price}, {disc});"
        )

# ==========================================
# 6. HISTORIA I LOGI
# ==========================================
sql_statements.append("-- 6. HISTORIA STATUSÓW (Symulacja wpisów)")
# Generujemy po jednym wpisie historycznym dla każdego zamówienia (status początkowy)
for oid in order_ids:
    sql_statements.append(
        f"INSERT INTO [OrderStatusHistories] (OrderID, StatusID, BeginningDate) VALUES ({oid}, 1, DATEADD(day, -10, GETDATE()));"
    )

sql_statements.append("-- 7. LOGI")
sql_statements.append("INSERT INTO [SystemLogs] (Module, LogType, Message) VALUES ('System', 'Info', 'Inicjalizacja bazy danych danymi testowymi');")


# Sprzątanie
sql_statements.append("GO")
sql_statements.append("EXEC sp_msforeachtable \"ALTER TABLE ? CHECK CONSTRAINT all\";")
sql_statements.append("GO")
sql_statements.append(f"PRINT 'Wygenerowano dane testowe dla bazy {DB_NAME}';")

# Zapis do pliku
with open(OUTPUT_FILE, 'w', encoding='utf-8') as f:
    f.write('\n'.join(sql_statements))

print(f"Sukces! Plik '{OUTPUT_FILE}' został wygenerowany. Otwórz go w SSMS i uruchom.")
