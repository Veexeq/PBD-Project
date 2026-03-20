# 🚀 Installation & Setup Guide

This document provides a step-by-step guide to deploying the **Furniture Production & Sales Management System** on a Microsoft SQL Server environment.

---

## 📋 Prerequisites

*   **Database Engine:** MS SQL Server 2016 or newer (required for `OPENJSON` support).
*   **Management Tool:** SQL Server Management Studio (SSMS) or Azure Data Studio.
*   **Scripting:** Python 3.8+ (optional, only required if you want to generate fresh mock data).

---

## 🛠️ Step-by-Step Installation

To ensure all foreign key relationships and dependencies are respected, execute the SQL scripts in the following order:

### 1. Database Schema
Creates the 24 tables, primary keys, and initial check constraints.
*   **Script:** `DDL_Initialize_DB.sql`

### 2. Database Views
Implements the reporting layer, including financial cost analysis and production planning.
*   **Script:** `DDL_Initialize_Views.sql`

### 3. Business Logic (Procedures & Triggers)
Implements automation, JSON order processing, and the automated status history auditing system.
*   **Script:** `new_procedures.sql`

### 4. Seed Data (Mock Data)
Populates the dictionaries and transactional tables with ~100 realistic records.
*   **Script:** `DML_Seed_Data.sql`
*   *Technical Note:* This script temporarily disables constraint checking for high-performance bulk loading. Constraints are automatically re-enabled at the end of the script.

---

## 🐍 Using the Data Generator (Optional)

If you wish to generate a fresh set of randomized data instead of using the provided `DML_Seed_Data.sql`, follow these steps:

1.  **Install Requirements:**
    (Highly recommended: create a **virtual environment** beforehand). Navigate to the `scripts/python` folder and run:
    ```bash
    pip install -r requirements.txt
    ```
2.  **Run the Generator:**
    ```bash
    python data_gen.py
    ```
3.  **Deploy:**
    A new file named `seed_data.sql` will be created. Run this file in SSMS to populate your database.

---

## ✅ System Verification

Once the installation is complete, verify the integrity of the system by running the built-in unit tests:

1.  **Open:** `TEST_All_Tests.sql`.
2.  **Execute:** The script runs modular tests for **Sales**, **Production**, and **Supply** within a transaction.
3.  **Check Output:** All tests should return `PASSED` in the Messages tab. The script will automatically roll back all changes, leaving your seed data intact.

---

## 🧹 Maintenance & Reset

If you need to wipe the database and start over:
1.  Run `DUMP_Drop_DB_Contents.sql`. It will drop all constraints, tables, views, and procedures in the correct sequence.
2.  Repeat the **Deployment Steps** above.