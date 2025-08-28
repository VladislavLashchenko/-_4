-------------------------------------------------------------
-- Практична робота №4 (Варіант 14 – Нотаріальна контора)
-- Тема: Робота з тригерами у MS SQL Server
-------------------------------------------------------------

-- Підключаємось до бази даних (перед цим потрібно створити її вручну)
USE NotaryOffice;
GO

-------------------------------------------------------------
-- ОЧИЩЕННЯ СХЕМИ (щоб уникнути помилок при повторному запуску)
-------------------------------------------------------------
-- Видаляємо тригери, якщо вони існують
IF OBJECT_ID('trg_AfterInsert_Client', 'TR') IS NOT NULL DROP TRIGGER trg_AfterInsert_Client;
IF OBJECT_ID('trg_AfterUpdate_Client', 'TR') IS NOT NULL DROP TRIGGER trg_AfterUpdate_Client;
IF OBJECT_ID('trg_AfterDelete_Client', 'TR') IS NOT NULL DROP TRIGGER trg_AfterDelete_Client;
IF OBJECT_ID('trg_CheckDeal_Insert', 'TR') IS NOT NULL DROP TRIGGER trg_CheckDeal_Insert;
IF OBJECT_ID('trg_CheckDeal_Update', 'TR') IS NOT NULL DROP TRIGGER trg_CheckDeal_Update;
IF OBJECT_ID('trg_AfterDelete_Deal', 'TR') IS NOT NULL DROP TRIGGER trg_AfterDelete_Deal;
GO

-- Видаляємо таблиці у правильному порядку (спочатку залежні)
IF OBJECT_ID('Deals', 'U') IS NOT NULL DROP TABLE Deals;
IF OBJECT_ID('Services', 'U') IS NOT NULL DROP TABLE Services;
IF OBJECT_ID('Clients', 'U') IS NOT NULL DROP TABLE Clients;
GO

-------------------------------------------------------------
-- СТВОРЕННЯ ТАБЛИЦЬ
-------------------------------------------------------------

-- Таблиця "Клієнти" (зберігає інформацію про клієнтів нотаріальної контори)
CREATE TABLE Clients (
    ClientId INT PRIMARY KEY IDENTITY(1,1),   -- Унікальний ідентифікатор клієнта (автонумерація)
    Name NVARCHAR(100) NOT NULL,              -- Назва організації або ПІБ клієнта
    ActivityType NVARCHAR(100),               -- Тип діяльності (будівництво, торгівля тощо)
    Address NVARCHAR(200),                    -- Адреса клієнта
    Phone NVARCHAR(20)                        -- Контактний телефон
);
GO

-- Таблиця "Послуги" (які нотаріус надає)
CREATE TABLE Services (
    ServiceId INT PRIMARY KEY IDENTITY(1,1),  -- Унікальний ідентифікатор послуги
    Title NVARCHAR(100) NOT NULL,             -- Назва послуги
    Description NVARCHAR(300)                 -- Опис послуги
);
GO

-- Таблиця "Угоди" (зв’язує клієнтів і послуги)
CREATE TABLE Deals (
    DealId INT PRIMARY KEY IDENTITY(1,1),     -- Унікальний ідентифікатор угоди
    ClientId INT NOT NULL,                    -- Клієнт, який замовив послугу
    ServiceId INT NOT NULL,                   -- Послуга, яку замовили
    Amount DECIMAL(12,2) NOT NULL,            -- Сума угоди
    Commission DECIMAL(12,2) NOT NULL,        -- Комісія нотаріуса
    DealDescription NVARCHAR(300),            -- Текстовий опис угоди
    FOREIGN KEY (ClientId) REFERENCES Clients(ClientId),
    FOREIGN KEY (ServiceId) REFERENCES Services(ServiceId)
);
GO

-------------------------------------------------------------
-- ДОДАЄМО ТЕСТОВІ ДАНІ
-------------------------------------------------------------
INSERT INTO Clients (Name, ActivityType, Address, Phone) VALUES
(N'ТОВ Альфа', N'Будівництво', N'Київ, вул. Хрещатик, 12', N'380501112233'),
(N'ФОП Бондаренко', N'Роздрібна торгівля', N'Дніпро, вул. Гагаріна, 25', N'380931234567');
GO

INSERT INTO Services (Title, Description) VALUES
(N'Оформлення довіреності', N'Нотаріальне завірення довіреності'),
(N'Посвідчення договору', N'Юридичне оформлення договорів');
GO

INSERT INTO Deals (ClientId, ServiceId, Amount, Commission, DealDescription) VALUES
(1, 1, 5000.00, 500.00, N'Довіреність на представництво'),
(2, 2, 20000.00, 1500.00, N'Договір купівлі-продажу');
GO

-------------------------------------------------------------
-- СТВОРЕННЯ ТРИГЕРІВ
-------------------------------------------------------------

-- 1. Після вставки клієнта → показуємо доданий рядок
CREATE TRIGGER trg_AfterInsert_Client
ON Clients
AFTER INSERT
AS
BEGIN
    SELECT N'✅ Новий клієнт був успішно доданий!' AS Message, *
    FROM inserted;
END;
GO

-- 2. Після оновлення клієнта → показуємо оновлений рядок
CREATE TRIGGER trg_AfterUpdate_Client
ON Clients
AFTER UPDATE
AS
BEGIN
    SELECT N'✏️ Дані клієнта були змінені!' AS Message, *
    FROM inserted;
END;
GO

-- 3. Після видалення клієнта → видаляємо його угоди і показуємо, що видалено
CREATE TRIGGER trg_AfterDelete_Client
ON Clients
AFTER DELETE
AS
BEGIN
    DELETE FROM Deals
    WHERE ClientId IN (SELECT ClientId FROM deleted);

    SELECT N'❌ Клієнт був видалений! Разом з ним видалено його угоди' AS Message, *
    FROM deleted;
END;
GO

-- 4. При вставці угоди → перевіряємо коректність суми та комісії
CREATE TRIGGER trg_CheckDeal_Insert
ON Deals
INSTEAD OF INSERT
AS
BEGIN
    DECLARE @Amount DECIMAL(12,2);
    DECLARE @Commission DECIMAL(12,2);

    SELECT @Amount = Amount, @Commission = Commission FROM inserted;

    -- Забороняємо суму ≤ 0
    IF @Amount <= 0
    BEGIN
        RAISERROR (N'❌ Сума угоди повинна бути більше 0', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- Забороняємо комісію більшу за суму
    IF @Commission > @Amount
    BEGIN
        RAISERROR (N'❌ Комісія не може перевищувати суму угоди', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- Якщо все добре → вставляємо рядок і показуємо його
    INSERT INTO Deals (ClientId, ServiceId, Amount, Commission, DealDescription)
    SELECT ClientId, ServiceId, Amount, Commission, DealDescription
    FROM inserted;

    SELECT N'✅ Нова угода успішно додана!' AS Message, *
    FROM inserted;
END;
GO

-- 5. Після оновлення угоди → перевіряємо, щоб сума була > 0
CREATE TRIGGER trg_CheckDeal_Update
ON Deals
AFTER UPDATE
AS
BEGIN
    IF EXISTS (SELECT * FROM inserted WHERE Amount <= 0)
    BEGIN
        RAISERROR (N'❌ Сума угоди повинна бути більше 0', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    SELECT N'✏️ Угода була оновлена успішно!' AS Message, *
    FROM inserted;
END;
GO

-- 6. Після видалення угоди → показуємо видалений рядок
CREATE TRIGGER trg_AfterDelete_Deal
ON Deals
AFTER DELETE
AS
BEGIN
    SELECT N'❌ Угода була видалена!' AS Message, *
    FROM deleted;
END;
GO

-------------------------------------------------------------
-- ТЕСТУВАННЯ ТРИГЕРІВ
-------------------------------------------------------------

-- 1. Додаємо нового клієнта → спрацює trg_AfterInsert_Client
INSERT INTO Clients (Name, ActivityType, Address, Phone)
VALUES (N'ТОВ Юрконсалт', N'Юридичні послуги', N'Харків, вул. Сумська, 80', N'380671234999');
GO

-- 2. Оновлюємо клієнта → спрацює trg_AfterUpdate_Client
UPDATE Clients
SET Phone = N'380991112233'
WHERE ClientId = 1;
GO

-- 3. Видаляємо клієнта (ID = 2) → спрацює trg_AfterDelete_Client
DELETE FROM Clients WHERE ClientId = 2;
GO

-- 4. Додаємо коректну угоду → спрацює trg_CheckDeal_Insert
INSERT INTO Deals (ClientId, ServiceId, Amount, Commission, DealDescription)
VALUES (1, 2, 15000, 1000, N'Посвідчення договору оренди');
GO

-- 5. Додаємо некоректну угоду (сума < 0) → викличе помилку
INSERT INTO Deals (ClientId, ServiceId, Amount, Commission, DealDescription)
VALUES (1, 1, -500, 100, N'Некоректна угода');
GO

-- 6. Оновлюємо угоду з некоректною сумою (0) → викличе помилку
UPDATE Deals
SET Amount = 0
WHERE DealId = 1;
GO

-- 7. Видаляємо угоду (ID = 1) → спрацює trg_AfterDelete_Deal
DELETE FROM Deals WHERE DealId = 1;
GO
