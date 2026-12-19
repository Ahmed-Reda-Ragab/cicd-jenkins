CREATE DATABASE IF NOT EXISTS appdb;
USE appdb;

CREATE TABLE IF NOT EXISTS tasks (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  description TEXT NULL,
  status ENUM('pending','completed') NOT NULL DEFAULT 'pending',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

INSERT INTO tasks (name, description, status)
SELECT 'Buy groceries', 'Milk, eggs, bread, and coffee', 'pending'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE name = 'Buy groceries');

INSERT INTO tasks (name, description, status)
SELECT 'Read project documentation', 'Review the requirements and design decisions', 'completed'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE name = 'Read project documentation');

INSERT INTO tasks (name, description, status)
SELECT 'Update deployment scripts', 'Prepare Docker Compose and environment variables', 'pending'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE name = 'Update deployment scripts');

INSERT INTO tasks (name, description, status)
SELECT 'Schedule team meeting', 'Book conference room for planning session', 'pending'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE name = 'Schedule team meeting');

INSERT INTO tasks (name, description, status)
SELECT 'Clean workspace', 'Organize files and remove old containers', 'completed'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE name = 'Clean workspace');
