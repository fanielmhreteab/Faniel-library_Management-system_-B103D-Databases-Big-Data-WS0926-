-- =====================================================
-- Library Management System (MySQL 8 / MariaDB 10.5+)
-- =====================================================
DROP DATABASE IF EXISTS library_db;
CREATE DATABASE library_db;
USE library_db;

-- ---------- 1. SCHEMA ----------

CREATE TABLE authors (
    author_id   INT AUTO_INCREMENT PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    country     VARCHAR(60)
);

CREATE TABLE categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    name        VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE books (
    book_id      INT AUTO_INCREMENT PRIMARY KEY,
    isbn         CHAR(13) NOT NULL UNIQUE,
    title        VARCHAR(200) NOT NULL,
    category_id  INT NOT NULL,
    publish_year SMALLINT CHECK (publish_year BETWEEN 1400 AND 2100),
    FOREIGN KEY (category_id) REFERENCES categories(category_id)
);

-- Many-to-many: a book can have several authors, an author several books
CREATE TABLE book_authors (
    book_id   INT NOT NULL,
    author_id INT NOT NULL,
    PRIMARY KEY (book_id, author_id),
    FOREIGN KEY (book_id)   REFERENCES books(book_id)     ON DELETE CASCADE,
    FOREIGN KEY (author_id) REFERENCES authors(author_id) ON DELETE CASCADE
);

-- Physical copies of a book (a title may have many copies)
CREATE TABLE book_copies (
    copy_id   INT AUTO_INCREMENT PRIMARY KEY,
    book_id   INT NOT NULL,
    shelf_loc VARCHAR(20),
    status    ENUM('available','borrowed','lost') NOT NULL DEFAULT 'available',
    FOREIGN KEY (book_id) REFERENCES books(book_id) ON DELETE CASCADE
);

CREATE TABLE members (
    member_id   INT AUTO_INCREMENT PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    email       VARCHAR(120) NOT NULL UNIQUE,
    phone       VARCHAR(20),
    joined_date DATE NOT NULL DEFAULT (CURRENT_DATE)
);

CREATE TABLE staff (
    staff_id  INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    role      VARCHAR(50) NOT NULL
);

CREATE TABLE loans (
    loan_id     INT AUTO_INCREMENT PRIMARY KEY,
    copy_id     INT NOT NULL,
    member_id   INT NOT NULL,
    staff_id    INT NOT NULL,
    loan_date   DATE NOT NULL,
    due_date    DATE NOT NULL,
    return_date DATE NULL,
    CHECK (due_date >= loan_date),
    CHECK (return_date IS NULL OR return_date >= loan_date),
    FOREIGN KEY (copy_id)   REFERENCES book_copies(copy_id),
    FOREIGN KEY (member_id) REFERENCES members(member_id),
    FOREIGN KEY (staff_id)  REFERENCES staff(staff_id)
);

CREATE TABLE fines (
    fine_id   INT AUTO_INCREMENT PRIMARY KEY,
    loan_id   INT NOT NULL UNIQUE,            -- at most one fine per loan
    amount    DECIMAL(6,2) NOT NULL CHECK (amount > 0),
    paid      BOOLEAN NOT NULL DEFAULT FALSE,
    FOREIGN KEY (loan_id) REFERENCES loans(loan_id)
);

-- Index for the most frequent lookups
CREATE INDEX idx_loans_member ON loans(member_id);
CREATE INDEX idx_books_title  ON books(title);

-- ---------- 2. SAMPLE DATA ----------

INSERT INTO authors (full_name, country) VALUES
 ('George Orwell','UK'), ('Yuval Noah Harari','Israel'),
 ('Ramez Elmasri','USA'), ('Shamkant Navathe','USA');

INSERT INTO categories (name) VALUES ('Fiction'), ('History'), ('Computer Science');

INSERT INTO books (isbn, title, category_id, publish_year) VALUES
 ('9780451524935','1984',1,1949),
 ('9780062316097','Sapiens',2,2011),
 ('9780133970777','Fundamentals of Database Systems',3,2015);

INSERT INTO book_authors VALUES (1,1),(2,2),(3,3),(3,4);

INSERT INTO book_copies (book_id, shelf_loc) VALUES
 (1,'A1'),(1,'A1'),(2,'B2'),(3,'C3'),(3,'C3');

INSERT INTO members (full_name, email, phone) VALUES
 ('Ali Khan','ali@example.com','0111'),
 ('Sara Ahmed','sara@example.com','0222'),
 ('John Smith','john@example.com',NULL);

INSERT INTO staff (full_name, role) VALUES ('Mia Lopez','Librarian'),('Omar Hassan','Assistant');

INSERT INTO loans (copy_id, member_id, staff_id, loan_date, due_date, return_date) VALUES
 (1,1,1,'2026-10-01','2026-10-15','2026-10-12'),
 (3,2,1,'2026-10-05','2026-10-19','2026-10-28'),  -- returned late
 (4,1,2,'2026-11-10','2026-11-24',NULL);          -- overdue, still out

UPDATE book_copies SET status='borrowed' WHERE copy_id IN (4);

INSERT INTO fines (loan_id, amount) VALUES (2, 4.50);

-- ---------- 3. DEMO QUERIES ----------

-- Q1 JOIN: books with their authors (many-to-many)
SELECT b.title, GROUP_CONCAT(a.full_name SEPARATOR ', ') AS authors
FROM books b
JOIN book_authors ba ON ba.book_id = b.book_id
JOIN authors a       ON a.author_id = ba.author_id
GROUP BY b.book_id, b.title;

-- Q2 Available copies per title
SELECT b.title, COUNT(*) AS available_copies
FROM books b
JOIN book_copies c ON c.book_id = b.book_id
WHERE c.status = 'available'
GROUP BY b.book_id, b.title;

-- Q3 Overdue loans (not returned, past due date)
SELECT m.full_name, b.title, l.due_date,
       DATEDIFF(CURRENT_DATE, l.due_date) AS days_overdue
FROM loans l
JOIN members m     ON m.member_id = l.member_id
JOIN book_copies c ON c.copy_id   = l.copy_id
JOIN books b       ON b.book_id   = c.book_id
WHERE l.return_date IS NULL AND l.due_date < CURRENT_DATE;

-- Q4 Aggregation: loans per member, most active first
SELECT m.full_name, COUNT(l.loan_id) AS total_loans
FROM members m
LEFT JOIN loans l ON l.member_id = m.member_id
GROUP BY m.member_id, m.full_name
ORDER BY total_loans DESC;

-- Q5 Subquery: members with unpaid fines
SELECT full_name FROM members
WHERE member_id IN (
    SELECT l.member_id FROM loans l
    JOIN fines f ON f.loan_id = l.loan_id
    WHERE f.paid = FALSE);

-- Q6 Most popular category
SELECT cat.name, COUNT(*) AS times_borrowed
FROM loans l
JOIN book_copies c ON c.copy_id = l.copy_id
JOIN books b       ON b.book_id = c.book_id
JOIN categories cat ON cat.category_id = b.category_id
GROUP BY cat.category_id, cat.name
ORDER BY times_borrowed DESC;

-- ---------- 4. UPDATE / DELETE OPERATIONS ----------

-- Return a book (update loan + copy status)
UPDATE loans SET return_date = '2026-11-30' WHERE loan_id = 3;
UPDATE book_copies SET status = 'available' WHERE copy_id = 4;

-- Mark a fine as paid
UPDATE fines SET paid = TRUE WHERE loan_id = 2;

-- Delete a member with no loans (FK prevents deleting ones with loan history)
INSERT INTO members (full_name, email) VALUES ('Temp User','temp@example.com');
DELETE FROM members WHERE email = 'temp@example.com';

-- ---------- 5. TRIGGER + VIEW (bonus) ----------

-- Automatically create a fine when a book is returned late (0.50 per day)
DELIMITER //
CREATE TRIGGER trg_late_fine
AFTER UPDATE ON loans
FOR EACH ROW
BEGIN
    IF NEW.return_date IS NOT NULL AND OLD.return_date IS NULL
       AND NEW.return_date > NEW.due_date THEN
        INSERT INTO fines (loan_id, amount)
        VALUES (NEW.loan_id, DATEDIFF(NEW.return_date, NEW.due_date) * 0.50);
    END IF;
END//
DELIMITER ;

CREATE VIEW v_current_loans AS
SELECT l.loan_id, m.full_name AS member, b.title, l.due_date
FROM loans l
JOIN members m     ON m.member_id = l.member_id
JOIN book_copies c ON c.copy_id   = l.copy_id
JOIN books b       ON b.book_id   = c.book_id
WHERE l.return_date IS NULL;
