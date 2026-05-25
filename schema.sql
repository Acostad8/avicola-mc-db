-- =====================================================================
-- AVICOLA MC — SCHEMA
-- Base de Datos PostgreSQL
-- Fecha: 2026-05-21
-- Contiene: Tablas, Restricciones Únicas, Validaciones (CHECK),
--           Índices y Claves Foráneas
-- NOTA: Ejecutar este archivo ANTES que triggers.sql
-- =====================================================================


-- =====================================================================
-- TABLAS
-- =====================================================================

CREATE TABLE categories (
    category_id        INTEGER NOT NULL,
    name               VARCHAR(50) NOT NULL,
    description        TEXT,
    parent_category_id INTEGER,
    CONSTRAINT category_pk PRIMARY KEY (category_id)
);

CREATE TABLE races (
    id_race            INTEGER NOT NULL,
    name               VARCHAR(50) NOT NULL,
    avg_lifespan_weeks INTEGER NOT NULL,
    avg_weight_kg      NUMERIC NOT NULL,
    description        TEXT,
    CONSTRAINT race_pk PRIMARY KEY (id_race)
);

CREATE TABLE sheds (
    shed_id  INTEGER NOT NULL,
    name     VARCHAR(50) NOT NULL,
    capacity INTEGER NOT NULL,
    area     NUMERIC NOT NULL,
    status   CHAR(1) NOT NULL,
    CONSTRAINT shed_pk PRIMARY KEY (shed_id)
);

CREATE TABLE suppliers (
    supplier_nit VARCHAR(20) NOT NULL,
    name         VARCHAR(50) NOT NULL,
    phone        VARCHAR(20) NOT NULL,
    is_active    CHAR(1) NOT NULL,
    email        VARCHAR(50),
    address      VARCHAR(50),
    CONSTRAINT supplier_pk PRIMARY KEY (supplier_nit)
);

CREATE TABLE users (
    user_id          INTEGER NOT NULL,
    first_name       VARCHAR(50) NOT NULL,
    second_name      VARCHAR(50),
    first_lastname   VARCHAR(50) NOT NULL,
    second_lastname  VARCHAR(50),
    phone            VARCHAR(20) NOT NULL,
    email            VARCHAR(50) NOT NULL,
    password         VARCHAR(10) NOT NULL,
    role             CHAR(1) NOT NULL,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_access_date DATE,
    shed_id          INTEGER,
    CONSTRAINT user_pk PRIMARY KEY (user_id)
);

CREATE TABLE batches (
    shed_id          INTEGER NOT NULL,
    id_race          INTEGER NOT NULL,
    id_batch         INTEGER NOT NULL,
    entry_date       DATE NOT NULL,
    initial_quantity INTEGER NOT NULL,
    current_quantity INTEGER NOT NULL,
    status           CHAR(1) NOT NULL,
    age_weeks        INTEGER NOT NULL,
    close_date       DATE,
    CONSTRAINT batch_pk PRIMARY KEY (id_batch)
);

CREATE TABLE supplies (
    supply_id   INTEGER NOT NULL,
    name        VARCHAR(50) NOT NULL,
    stock_qty   NUMERIC NOT NULL,
    min_stock   NUMERIC NOT NULL,
    type        VARCHAR(50) NOT NULL,
    category_id INTEGER NOT NULL,
    CONSTRAINT supplies_pk PRIMARY KEY (supply_id)
);

CREATE TABLE posture_curves (
    curve_id                INTEGER NOT NULL,
    week                    INTEGER NOT NULL,
    expected_production_pct NUMERIC NOT NULL,
    expected_weight         NUMERIC NOT NULL,
    id_race                 INTEGER NOT NULL,
    posture_date            DATE NOT NULL,
    CONSTRAINT posture_curve_pk PRIMARY KEY (id_race, week)
);

CREATE TABLE purchases (
    purchase_id    INTEGER NOT NULL,
    purchases_date DATE NOT NULL,
    total_cost     NUMERIC NOT NULL,
    user_id        INTEGER NOT NULL,
    supplier_nit   VARCHAR(20) NOT NULL,
    CONSTRAINT purchase_pk PRIMARY KEY (purchase_id)
);

CREATE TABLE purchase_details (
    detail_id   INTEGER NOT NULL,
    quantity    INTEGER NOT NULL,
    unit_price  NUMERIC NOT NULL,
    subtotal    NUMERIC NOT NULL,
    supply_id   INTEGER NOT NULL,
    purchase_id INTEGER NOT NULL,
    CONSTRAINT purchase_detail_pk PRIMARY KEY (detail_id, purchase_id)
);

CREATE TABLE daily_productions (
    production_id   INTEGER NOT NULL,
    production_date DATE NOT NULL,
    eggs_collected  INTEGER NOT NULL,
    notes           TEXT,
    user_id         INTEGER NOT NULL,
    id_batch        INTEGER NOT NULL,
    CONSTRAINT daily_production_pk PRIMARY KEY (production_id)
);

CREATE TABLE food_consumptions (
    consumption_id    INTEGER NOT NULL,
    consumptions_date DATE NOT NULL,
    quantity          INTEGER NOT NULL,
    unit              VARCHAR(20) NOT NULL,
    observations      TEXT,
    supply_id         INTEGER NOT NULL,
    user_id           INTEGER NOT NULL,
    id_batch          INTEGER NOT NULL,
    CONSTRAINT food_consumptions_pk PRIMARY KEY (consumption_id)
);

CREATE TABLE mortalities (
    mortality_id   INTEGER NOT NULL,
    mortality_date DATE NOT NULL,
    quantity       INTEGER NOT NULL,
    observations   TEXT,
    user_id        INTEGER NOT NULL,
    id_batch       INTEGER NOT NULL,
    CONSTRAINT mortality_pk PRIMARY KEY (mortality_id)
);

CREATE TABLE treatment_records (
    treatment_id   INTEGER NOT NULL,
    treatment_date DATE NOT NULL,
    type           VARCHAR(80) NOT NULL,
    user_id        INTEGER NOT NULL,
    supply_id      INTEGER NOT NULL,
    id_batch       INTEGER NOT NULL,
    quantity       NUMERIC NOT NULL,
    observations   TEXT,
    CONSTRAINT treatment_record_pk PRIMARY KEY (treatment_id)
);

CREATE TABLE audit_logs (
    audit_id   BIGSERIAL PRIMARY KEY,
    table_name VARCHAR(50) NOT NULL,
    operation  VARCHAR(10) NOT NULL,
    record_id  TEXT NOT NULL,
    old_data   JSONB,
    new_data   JSONB,
    changed_by INTEGER,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- =====================================================================
-- RESTRICCIONES ÚNICAS (UNIQUE)
-- =====================================================================

-- Un solo registro diario por lote en producción
ALTER TABLE daily_productions
    ADD CONSTRAINT uk_batch_production_date UNIQUE (id_batch, production_date);

-- Un solo registro diario por lote en consumo de alimento
ALTER TABLE food_consumptions
    ADD CONSTRAINT uk_batch_consumptions_date UNIQUE (id_batch, consumptions_date);

-- Un solo registro diario por lote en mortalidad
ALTER TABLE mortalities
    ADD CONSTRAINT uk_batch_mortality_date UNIQUE (id_batch, mortality_date);

-- Sin duplicados en tratamientos (mismo lote, fecha y tipo)
ALTER TABLE treatment_records
    ADD CONSTRAINT uk_treatment_unique UNIQUE (id_batch, treatment_date, type);

-- Email único por usuario (sin distinción de mayúsculas)
CREATE UNIQUE INDEX uk_user_email ON users (LOWER(email));

-- Solo un lote activo por galpón
CREATE UNIQUE INDEX uk_active_batch_per_shed ON batches (shed_id) WHERE status = 'A';

-- Un usuario encargado por galpón
CREATE UNIQUE INDEX user_shed_idx ON users (shed_id);


-- =====================================================================
-- RESTRICCIONES DE VALIDACIÓN (CHECK)
-- =====================================================================

-- Razas
ALTER TABLE races ADD CONSTRAINT chk_race_lifespan CHECK (avg_lifespan_weeks > 0);
ALTER TABLE races ADD CONSTRAINT chk_race_weight    CHECK (avg_weight_kg > 0);

-- Proveedores
ALTER TABLE suppliers ADD CONSTRAINT chk_supplier_active CHECK (is_active IN ('Y', 'N'));

-- Usuarios
ALTER TABLE users ADD CONSTRAINT chk_user_role  CHECK (role IN ('A', 'E'));
ALTER TABLE users ADD CONSTRAINT chk_user_email CHECK (email IS NULL OR email LIKE '%@%.%');
ALTER TABLE users ADD CONSTRAINT chk_user_phone CHECK (phone ~ '^[0-9]{10}$');
ALTER TABLE users ADD CONSTRAINT chk_user_shed_by_role CHECK (
    (role = 'A' AND shed_id IS NULL)
    OR
    (role = 'E' AND shed_id IS NOT NULL)
);

-- Galpones
ALTER TABLE sheds ADD CONSTRAINT chk_shed_capacity CHECK (capacity > 0);
ALTER TABLE sheds ADD CONSTRAINT chk_shed_area     CHECK (area > 0);
ALTER TABLE sheds ADD CONSTRAINT chk_shed_status   CHECK (status IN ('A', 'I'));

-- Lotes
ALTER TABLE batches ADD CONSTRAINT chk_batch_initial_qty CHECK (initial_quantity > 0);
ALTER TABLE batches ADD CONSTRAINT chk_batch_current_qty CHECK (current_quantity >= 0);
ALTER TABLE batches ADD CONSTRAINT chk_batch_age         CHECK (age_weeks >= 0);
ALTER TABLE batches ADD CONSTRAINT chk_batch_status      CHECK (status IN ('A', 'I', 'F'));
ALTER TABLE batches ADD CONSTRAINT chk_batch_quantities  CHECK (current_quantity <= initial_quantity);
ALTER TABLE batches ADD CONSTRAINT chk_batch_dates       CHECK (close_date IS NULL OR close_date >= entry_date);

-- Curvas de postura
ALTER TABLE posture_curves ADD CONSTRAINT chk_curve_week          CHECK (week > 0);
ALTER TABLE posture_curves ADD CONSTRAINT chk_expected_production CHECK (expected_production_pct BETWEEN 0 AND 100);
ALTER TABLE posture_curves ADD CONSTRAINT chk_expected_weight     CHECK (expected_weight > 0);

-- Producción diaria
ALTER TABLE daily_productions ADD CONSTRAINT chk_eggs_collected CHECK (eggs_collected >= 0);

-- Consumo de alimento
ALTER TABLE food_consumptions ADD CONSTRAINT chk_food_unit     CHECK (unit IN ('KG'));
ALTER TABLE food_consumptions ADD CONSTRAINT chk_food_quantity CHECK (quantity > 0);

-- Mortalidades
ALTER TABLE mortalities ADD CONSTRAINT chk_mortality_quantity CHECK (quantity > 0);

-- Insumos
ALTER TABLE supplies ADD CONSTRAINT chk_supply_stock     CHECK (stock_qty >= 0);
ALTER TABLE supplies ADD CONSTRAINT chk_supply_min_stock CHECK (min_stock >= 0);

-- Compras
ALTER TABLE purchases ADD CONSTRAINT chk_purchase_total CHECK (total_cost > 0);

-- Detalle de compras
ALTER TABLE purchase_details ADD CONSTRAINT chk_purchase_detail_quantity CHECK (quantity > 0);
ALTER TABLE purchase_details ADD CONSTRAINT chk_purchase_detail_price    CHECK (unit_price > 0);
ALTER TABLE purchase_details ADD CONSTRAINT chk_purchase_detail_subtotal CHECK (subtotal > 0);


-- =====================================================================
-- ÍNDICES DE RENDIMIENTO
-- =====================================================================

CREATE INDEX idx_audit_table_name ON audit_logs (table_name);
CREATE INDEX idx_audit_operation  ON audit_logs (operation);
CREATE INDEX idx_audit_changed_by ON audit_logs (changed_by);
CREATE INDEX idx_audit_changed_at ON audit_logs (changed_at);


-- =====================================================================
-- CLAVES FORÁNEAS (FOREIGN KEYS)
-- =====================================================================

-- categories (autoreferencia)
ALTER TABLE categories ADD CONSTRAINT category_fk FOREIGN KEY (parent_category_id)
    REFERENCES categories (category_id);

-- batches
ALTER TABLE batches ADD CONSTRAINT race_fk FOREIGN KEY (id_race) REFERENCES races (id_race);
ALTER TABLE batches ADD CONSTRAINT shed_fk FOREIGN KEY (shed_id) REFERENCES sheds (shed_id);

-- supplies
ALTER TABLE supplies ADD CONSTRAINT category_fk FOREIGN KEY (category_id)
    REFERENCES categories (category_id);

-- posture_curves
ALTER TABLE posture_curves ADD CONSTRAINT race_fk_v1 FOREIGN KEY (id_race)
    REFERENCES races (id_race);

-- purchases
ALTER TABLE purchases ADD CONSTRAINT supplier_fk FOREIGN KEY (supplier_nit)
    REFERENCES suppliers (supplier_nit);
ALTER TABLE purchases ADD CONSTRAINT user_fk_v8  FOREIGN KEY (user_id)
    REFERENCES users (user_id);

-- purchase_details
ALTER TABLE purchase_details ADD CONSTRAINT purchase_fk    FOREIGN KEY (purchase_id)
    REFERENCES purchases (purchase_id);
ALTER TABLE purchase_details ADD CONSTRAINT supplies_fk_v2 FOREIGN KEY (supply_id)
    REFERENCES supplies (supply_id);

-- daily_productions
ALTER TABLE daily_productions ADD CONSTRAINT batch_fk FOREIGN KEY (id_batch)
    REFERENCES batches (id_batch);
ALTER TABLE daily_productions ADD CONSTRAINT user_fk  FOREIGN KEY (user_id)
    REFERENCES users (user_id);

-- food_consumptions
ALTER TABLE food_consumptions ADD CONSTRAINT batch_fk_v1  FOREIGN KEY (id_batch)
    REFERENCES batches (id_batch);
ALTER TABLE food_consumptions ADD CONSTRAINT supplies_fk  FOREIGN KEY (supply_id)
    REFERENCES supplies (supply_id);
ALTER TABLE food_consumptions ADD CONSTRAINT user_fk_v1   FOREIGN KEY (user_id)
    REFERENCES users (user_id);

-- mortalities
ALTER TABLE mortalities ADD CONSTRAINT batch_fk_v3 FOREIGN KEY (id_batch)
    REFERENCES batches (id_batch);
ALTER TABLE mortalities ADD CONSTRAINT user_fk_v7  FOREIGN KEY (user_id)
    REFERENCES users (user_id);

-- treatment_records
ALTER TABLE treatment_records ADD CONSTRAINT batch_fk_v2    FOREIGN KEY (id_batch)
    REFERENCES batches (id_batch);
ALTER TABLE treatment_records ADD CONSTRAINT supplies_fk_v1 FOREIGN KEY (supply_id)
    REFERENCES supplies (supply_id);
ALTER TABLE treatment_records ADD CONSTRAINT user_fk_v6     FOREIGN KEY (user_id)
    REFERENCES users (user_id);

-- users
ALTER TABLE users ADD CONSTRAINT shed_fk FOREIGN KEY (shed_id)
    REFERENCES sheds (shed_id);
