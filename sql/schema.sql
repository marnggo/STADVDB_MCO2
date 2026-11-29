-- SimplifiedPayment schema. Run on server0, server1 AND server2 (homogeneous schema).
-- Works on MySQL 8.0.16+ and MariaDB 10.2+.
-- Rename the database if Rachel used another name; set SERVERx_DATABASE in .env to match.

CREATE DATABASE IF NOT EXISTS stadvdb;
USE stadvdb;

CREATE TABLE IF NOT EXISTS SimplifiedPayment (
  payment_id    INT           NOT NULL AUTO_INCREMENT PRIMARY KEY,
  customer_name VARCHAR(100)  NOT NULL,
  store_id      INT           NOT NULL,
  amount        DECIMAL(5, 2) NOT NULL,   -- max 999.99
  payment_date  DATETIME      NOT NULL,
  INDEX idx_store (store_id),
  INDEX idx_date (payment_date)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------------
-- Fragment guards (run ONLY on the matching node, after loading data):
--   server1:  ALTER TABLE SimplifiedPayment ADD CONSTRAINT chk_fragment CHECK (store_id = 1);
--   server2:  ALTER TABLE SimplifiedPayment ADD CONSTRAINT chk_fragment CHECK (store_id = 2);

-- ---------------------------------------------------------------------------
-- Global payment_id safeguard (run on ALL THREE nodes, after loading data):
-- Writes can start on any node (e.g. on server1 while server0 is down), so each
-- node must hand out ids nobody else will. Two parts:
--   1. Start new ids above every loaded id, on every node:
ALTER TABLE SimplifiedPayment AUTO_INCREMENT = 1000000;
--   2. The app sets, per connection, auto_increment_increment = 3 and
--      auto_increment_offset = 1/2/3 for server0/1/2 (see src/nodes.js), so
--      server0 makes ids = 1 (mod 3), server1 = 2 (mod 3), server2 = 0 (mod 3).
-- Replicated rows are written with their explicit id, so they never collide.

-- ---------------------------------------------------------------------------
-- App user (run on all three; replace the password):
--   CREATE USER 'mco2'@'%' IDENTIFIED BY 'change-me';
--   GRANT SELECT, INSERT, UPDATE, DELETE ON stadvdb.* TO 'mco2'@'%';
-- Keep '%': the app runs on Render, which connects from the internet without a fixed address.
