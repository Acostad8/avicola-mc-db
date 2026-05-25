-- =====================================================================
-- AVICOLA MC — TRIGGERS Y FUNCIONES
-- Base de Datos PostgreSQL
-- Fecha: 2026-05-21
-- Contiene: Funciones trigger y triggers organizados por funcionalidad
-- IMPORTANTE: Ejecutar schema.sql antes de este archivo
-- =====================================================================


-- =====================================================================
-- 1. INTEGRIDAD REFERENCIAL NO TRANSFERIBLE
--    Impide cambiar la FK de lote/raza una vez asignada (comportamiento Oracle)
-- =====================================================================

CREATE OR REPLACE FUNCTION prevent_batches_race_update()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.id_race IS DISTINCT FROM NEW.id_race THEN
        RAISE EXCEPTION 'Non Transferable FK constraint on table batches is violated';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER prevent_batches_race_update
    BEFORE UPDATE OF id_race ON batches
    FOR EACH ROW
    EXECUTE FUNCTION prevent_batches_race_update();

-- ─────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION prevent_daily_productions_batch_update()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.id_batch IS DISTINCT FROM NEW.id_batch THEN
        RAISE EXCEPTION 'Non Transferable FK constraint on table daily_productions is violated';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER prevent_daily_productions_batch_update
    BEFORE UPDATE OF id_batch ON daily_productions
    FOR EACH ROW
    EXECUTE FUNCTION prevent_daily_productions_batch_update();

-- ─────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION prevent_food_consumptions_batch_update()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.id_batch IS DISTINCT FROM NEW.id_batch THEN
        RAISE EXCEPTION 'Non Transferable FK constraint on table food_consumptions is violated';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER prevent_food_consumptions_batch_update
    BEFORE UPDATE OF id_batch ON food_consumptions
    FOR EACH ROW
    EXECUTE FUNCTION prevent_food_consumptions_batch_update();

-- ─────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION prevent_mortalities_batch_update()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.id_batch IS DISTINCT FROM NEW.id_batch THEN
        RAISE EXCEPTION 'Non Transferable FK constraint on table mortalities is violated';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER prevent_mortalities_batch_update
    BEFORE UPDATE OF id_batch ON mortalities
    FOR EACH ROW
    EXECUTE FUNCTION prevent_mortalities_batch_update();

-- ─────────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION prevent_treatment_records_batch_update()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.id_batch IS DISTINCT FROM NEW.id_batch THEN
        RAISE EXCEPTION 'Non Transferable FK constraint on table treatment_records is violated';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER prevent_treatment_records_batch_update
    BEFORE UPDATE OF id_batch ON treatment_records
    FOR EACH ROW
    EXECUTE FUNCTION prevent_treatment_records_batch_update();


-- =====================================================================
-- 2. CONTROL DE ACCESO POR GALPÓN
--    Valida que un usuario solo registre en el galpón que tiene asignado
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_user_batch_access()
RETURNS TRIGGER AS $$
DECLARE
    user_shed  INTEGER;
    batch_shed INTEGER;
    user_role  CHAR(1);
BEGIN
    SELECT role, shed_id
    INTO user_role, user_shed
    FROM users
    WHERE user_id = NEW.user_id;

    IF user_role = 'A' THEN
        RETURN NEW;
    END IF;

    SELECT shed_id
    INTO batch_shed
    FROM batches
    WHERE id_batch = NEW.id_batch;

    IF user_shed != batch_shed THEN
        RAISE EXCEPTION 'El usuario no puede registrar datos en un lote de otro galpón';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_production_access
    BEFORE INSERT OR UPDATE ON daily_productions
    FOR EACH ROW EXECUTE FUNCTION validate_user_batch_access();

CREATE TRIGGER trg_validate_mortality_access
    BEFORE INSERT OR UPDATE ON mortalities
    FOR EACH ROW EXECUTE FUNCTION validate_user_batch_access();

CREATE TRIGGER trg_validate_treatment_access
    BEFORE INSERT OR UPDATE ON treatment_records
    FOR EACH ROW EXECUTE FUNCTION validate_user_batch_access();

CREATE TRIGGER trg_validate_consumption_access
    BEFORE INSERT OR UPDATE ON food_consumptions
    FOR EACH ROW EXECUTE FUNCTION validate_user_batch_access();


-- =====================================================================
-- 3. CAPACIDAD DEL GALPÓN
--    Valida que la cantidad de aves del lote no supere la capacidad del galpón
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_batch_capacity()
RETURNS TRIGGER AS $$
DECLARE
    shed_capacity INTEGER;
BEGIN
    SELECT capacity
    INTO shed_capacity
    FROM sheds
    WHERE shed_id = NEW.shed_id;

    IF NEW.initial_quantity > shed_capacity THEN
        RAISE EXCEPTION
            'La cantidad inicial del lote (%) supera la capacidad del galpón (%)',
            NEW.initial_quantity, shed_capacity;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_batch_capacity
    BEFORE INSERT OR UPDATE OF initial_quantity, shed_id ON batches
    FOR EACH ROW EXECUTE FUNCTION validate_batch_capacity();


-- =====================================================================
-- 4. DESCUENTO DE AVES POR MORTALIDAD
--    Actualiza current_quantity del lote al registrar una mortalidad
-- =====================================================================

CREATE OR REPLACE FUNCTION update_batch_quantity_by_mortality()
RETURNS TRIGGER AS $$
DECLARE
    v_current_qty INTEGER;
BEGIN
    SELECT current_quantity INTO v_current_qty
    FROM batches WHERE id_batch = NEW.id_batch FOR UPDATE;

    IF v_current_qty < NEW.quantity THEN
        RAISE EXCEPTION 'La mortalidad supera la cantidad actual del lote';
    END IF;

    UPDATE batches
    SET current_quantity = current_quantity - NEW.quantity
    WHERE id_batch = NEW.id_batch;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_batch_quantity_by_mortality
    AFTER INSERT ON mortalities
    FOR EACH ROW EXECUTE FUNCTION update_batch_quantity_by_mortality();


-- =====================================================================
-- 5. CIERRE AUTOMÁTICO DEL LOTE
--    Cierra el lote (status = 'F') cuando current_quantity llega a cero
-- =====================================================================

CREATE OR REPLACE FUNCTION close_batch_when_empty()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.current_quantity = 0 THEN
        UPDATE batches
        SET status = 'F', close_date = CURRENT_DATE
        WHERE id_batch = NEW.id_batch;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_close_batch_when_empty
    AFTER UPDATE OF current_quantity ON batches
    FOR EACH ROW EXECUTE FUNCTION close_batch_when_empty();


-- =====================================================================
-- 6. VALIDACIÓN DE LOTE ACTIVO
--    Impide registros operativos en lotes inactivos o cerrados
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_active_batch()
RETURNS TRIGGER AS $$
DECLARE
    batch_status CHAR(1);
BEGIN
    SELECT status
    INTO batch_status
    FROM batches
    WHERE id_batch = NEW.id_batch FOR UPDATE;

    IF batch_status <> 'A' THEN
        RAISE EXCEPTION 'No se pueden registrar operaciones en un lote inactivo';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_active_batch_production
    BEFORE INSERT ON daily_productions
    FOR EACH ROW EXECUTE FUNCTION validate_active_batch();

CREATE TRIGGER trg_validate_active_batch_consumption
    BEFORE INSERT ON food_consumptions
    FOR EACH ROW EXECUTE FUNCTION validate_active_batch();

CREATE TRIGGER trg_validate_active_batch_mortality
    BEFORE INSERT ON mortalities
    FOR EACH ROW EXECUTE FUNCTION validate_active_batch();

CREATE TRIGGER trg_validate_active_batch_treatment
    BEFORE INSERT ON treatment_records
    FOR EACH ROW EXECUTE FUNCTION validate_active_batch();


-- =====================================================================
-- 7. GALPÓN ACTIVO PARA USUARIOS
--    Impide asignar un encargado a un galpón inactivo
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_user_shed_status()
RETURNS TRIGGER AS $$
DECLARE
    shed_status CHAR(1);
BEGIN
    IF NEW.role = 'E' THEN
        SELECT status
        INTO shed_status
        FROM sheds
        WHERE shed_id = NEW.shed_id;

        IF shed_status <> 'A' THEN
            RAISE EXCEPTION 'No se puede asignar un encargado a un galpón inactivo';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_user_shed_status
    BEFORE INSERT OR UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION validate_user_shed_status();


-- =====================================================================
-- 8. UN SOLO LOTE ACTIVO POR GALPÓN
--    Impide que exista más de un lote activo en el mismo galpón
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_one_active_batch_per_shed()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status = 'A' THEN
        IF EXISTS (
            SELECT 1 FROM batches
            WHERE shed_id = NEW.shed_id
              AND status   = 'A'
              AND id_batch <> NEW.id_batch
        ) THEN
            RAISE EXCEPTION 'Ya existe un lote activo en este galpón';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_one_active_batch_per_shed
    BEFORE INSERT OR UPDATE OF status, shed_id ON batches
    FOR EACH ROW EXECUTE FUNCTION validate_one_active_batch_per_shed();


-- =====================================================================
-- 9. GALPÓN ACTIVO PARA LOTES
--    Impide asignar un lote a un galpón inactivo
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_shed_active_for_batch()
RETURNS TRIGGER AS $$
DECLARE
    v_status CHAR(1);
BEGIN
    SELECT status
    INTO v_status
    FROM sheds
    WHERE shed_id = NEW.shed_id;

    IF v_status <> 'A' THEN
        RAISE EXCEPTION 'No se puede asignar un lote a un galpón inactivo';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_shed_active_for_batch
    BEFORE INSERT OR UPDATE OF shed_id ON batches
    FOR EACH ROW EXECUTE FUNCTION validate_shed_active_for_batch();


-- =====================================================================
-- 10. PRODUCCIÓN VS TAMAÑO DEL LOTE
--     Valida que los huevos recolectados no superen las aves activas
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_production_vs_batch_size()
RETURNS TRIGGER AS $$
DECLARE
    v_current_quantity INTEGER;
BEGIN
    SELECT current_quantity
    INTO v_current_quantity
    FROM batches
    WHERE id_batch = NEW.id_batch;

    IF NEW.eggs_collected > v_current_quantity THEN
        RAISE EXCEPTION
            'La producción (% huevos) no puede superar la cantidad de gallinas activas (%) en el lote',
            NEW.eggs_collected, v_current_quantity;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_production_vs_batch_size
    BEFORE INSERT OR UPDATE OF eggs_collected, id_batch ON daily_productions
    FOR EACH ROW EXECUTE FUNCTION validate_production_vs_batch_size();


-- =====================================================================
-- 11. CONTROL DE STOCK — CONSUMO DE ALIMENTO
--     Descuenta, ajusta o devuelve stock según la operación (INSERT/UPDATE/DELETE)
-- =====================================================================

CREATE OR REPLACE FUNCTION manage_supply_stock()
RETURNS TRIGGER AS $$
DECLARE
    current_stock    NUMERIC;
    stock_difference NUMERIC;
BEGIN

    -- INSERT: validar y descontar stock
    IF TG_OP = 'INSERT' THEN

        SELECT stock_qty INTO current_stock
        FROM supplies WHERE supply_id = NEW.supply_id FOR UPDATE;

        IF current_stock IS NULL THEN
            RAISE EXCEPTION 'El insumo no existe';
        END IF;

        IF current_stock < NEW.quantity THEN
            RAISE EXCEPTION 'Stock insuficiente. Disponible: %, solicitado: %',
                current_stock, NEW.quantity;
        END IF;

        UPDATE supplies SET stock_qty = stock_qty - NEW.quantity
        WHERE supply_id = NEW.supply_id;

        RETURN NEW;
    END IF;

    -- UPDATE: ajustar stock según cambio de cantidad o de insumo
    IF TG_OP = 'UPDATE' THEN

        IF OLD.supply_id <> NEW.supply_id THEN

            UPDATE supplies SET stock_qty = stock_qty + OLD.quantity
            WHERE supply_id = OLD.supply_id;

            SELECT stock_qty INTO current_stock
            FROM supplies WHERE supply_id = NEW.supply_id FOR UPDATE;

            IF current_stock < NEW.quantity THEN
                RAISE EXCEPTION 'Stock insuficiente para el nuevo insumo';
            END IF;

            UPDATE supplies SET stock_qty = stock_qty - NEW.quantity
            WHERE supply_id = NEW.supply_id;

        ELSE

            stock_difference := NEW.quantity - OLD.quantity;

            IF stock_difference > 0 THEN

                SELECT stock_qty INTO current_stock
                FROM supplies WHERE supply_id = NEW.supply_id FOR UPDATE;

                IF current_stock < stock_difference THEN
                    RAISE EXCEPTION 'Stock insuficiente para actualizar consumo';
                END IF;

                UPDATE supplies SET stock_qty = stock_qty - stock_difference
                WHERE supply_id = NEW.supply_id;

            ELSIF stock_difference < 0 THEN

                UPDATE supplies SET stock_qty = stock_qty + ABS(stock_difference)
                WHERE supply_id = NEW.supply_id;

            END IF;

        END IF;

        RETURN NEW;
    END IF;

    -- DELETE: devolver stock al eliminar el registro
    IF TG_OP = 'DELETE' THEN

        UPDATE supplies SET stock_qty = stock_qty + OLD.quantity
        WHERE supply_id = OLD.supply_id;

        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_manage_supply_stock ON food_consumptions;

CREATE TRIGGER trg_manage_supply_stock
    BEFORE INSERT OR UPDATE OR DELETE ON food_consumptions
    FOR EACH ROW EXECUTE FUNCTION manage_supply_stock();


-- =====================================================================
-- 12. CONTROL DE STOCK — COMPRAS
--     Aumenta el stock al registrar el detalle de una compra
-- =====================================================================

CREATE OR REPLACE FUNCTION increase_supply_stock()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE supplies
    SET stock_qty = stock_qty + NEW.quantity
    WHERE supply_id = NEW.supply_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_increase_supply_stock
    AFTER INSERT ON purchase_details
    FOR EACH ROW EXECUTE FUNCTION increase_supply_stock();


-- =====================================================================
-- 13. VALIDACIÓN DE FECHAS OPERATIVAS
--     Rechaza fechas futuras, anteriores al ingreso o posteriores al
--     cierre del lote (producción, mortalidad, consumo y tratamientos)
-- =====================================================================

CREATE OR REPLACE FUNCTION validate_operation_dates()
RETURNS TRIGGER AS $$
DECLARE
    batch_entry    DATE;
    batch_close    DATE;
    operation_date DATE;
BEGIN
    CASE TG_TABLE_NAME
        WHEN 'daily_productions' THEN operation_date := NEW.production_date;
        WHEN 'mortalities'       THEN operation_date := NEW.mortality_date;
        WHEN 'food_consumptions' THEN operation_date := NEW.consumptions_date;
        WHEN 'treatment_records' THEN operation_date := NEW.treatment_date;
        ELSE
            RAISE EXCEPTION 'Tabla no soportada por validate_operation_dates: %', TG_TABLE_NAME;
    END CASE;

    IF operation_date > CURRENT_DATE THEN
        RAISE EXCEPTION 'No se permiten fechas futuras en %', TG_TABLE_NAME;
    END IF;

    SELECT entry_date, close_date
    INTO batch_entry, batch_close
    FROM batches
    WHERE id_batch = NEW.id_batch;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El lote % no existe', NEW.id_batch;
    END IF;

    IF operation_date < batch_entry THEN
        RAISE EXCEPTION 'La fecha del registro (%) es anterior al ingreso del lote (%)',
            operation_date, batch_entry;
    END IF;

    IF batch_close IS NOT NULL AND operation_date > batch_close THEN
        RAISE EXCEPTION 'La fecha del registro (%) supera la fecha de cierre del lote (%)',
            operation_date, batch_close;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_dates_production
    BEFORE INSERT OR UPDATE ON daily_productions
    FOR EACH ROW EXECUTE FUNCTION validate_operation_dates();

CREATE TRIGGER trg_validate_dates_mortality
    BEFORE INSERT OR UPDATE ON mortalities
    FOR EACH ROW EXECUTE FUNCTION validate_operation_dates();

CREATE TRIGGER trg_validate_dates_consumption
    BEFORE INSERT OR UPDATE ON food_consumptions
    FOR EACH ROW EXECUTE FUNCTION validate_operation_dates();

CREATE TRIGGER trg_validate_dates_treatment
    BEFORE INSERT OR UPDATE ON treatment_records
    FOR EACH ROW EXECUTE FUNCTION validate_operation_dates();


-- =====================================================================
-- 14. CONTROL DE STOCK — TRATAMIENTOS
--     Descuenta stock de insumos al registrar un tratamiento
-- =====================================================================

CREATE OR REPLACE FUNCTION decrease_treatment_supply_stock()
RETURNS TRIGGER AS $$
DECLARE
    current_stock NUMERIC;
BEGIN
    SELECT stock_qty INTO current_stock
    FROM supplies WHERE supply_id = NEW.supply_id FOR UPDATE;

    IF current_stock IS NULL THEN
        RAISE EXCEPTION 'El insumo no existe';
    END IF;

    IF current_stock < NEW.quantity THEN
        RAISE EXCEPTION 'Stock insuficiente para el tratamiento';
    END IF;

    UPDATE supplies
    SET stock_qty = stock_qty - NEW.quantity
    WHERE supply_id = NEW.supply_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_decrease_treatment_stock
    BEFORE INSERT ON treatment_records
    FOR EACH ROW EXECUTE FUNCTION decrease_treatment_supply_stock();


-- =====================================================================
-- 15. AUDITORÍA GENERAL
--     Registra INSERT, UPDATE y DELETE en audit_logs para todas las
--     tablas operativas principales
-- =====================================================================

CREATE OR REPLACE FUNCTION audit_trigger()
RETURNS TRIGGER AS $$
DECLARE
    record_id_value  TEXT;
    changed_by_value INTEGER;
BEGIN

    IF TG_OP = 'INSERT' THEN

        record_id_value  := to_jsonb(NEW) ->> TG_ARGV[0];
        changed_by_value := (to_jsonb(NEW) ->> 'user_id')::INTEGER;

        INSERT INTO audit_logs (table_name, operation, record_id, new_data, changed_by)
        VALUES (TG_TABLE_NAME, TG_OP, record_id_value, to_jsonb(NEW), changed_by_value);

        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN

        record_id_value  := to_jsonb(NEW) ->> TG_ARGV[0];
        changed_by_value := (to_jsonb(NEW) ->> 'user_id')::INTEGER;

        INSERT INTO audit_logs (table_name, operation, record_id, old_data, new_data, changed_by)
        VALUES (TG_TABLE_NAME, TG_OP, record_id_value, to_jsonb(OLD), to_jsonb(NEW), changed_by_value);

        RETURN NEW;
    END IF;

    IF TG_OP = 'DELETE' THEN

        record_id_value  := to_jsonb(OLD) ->> TG_ARGV[0];
        changed_by_value := (to_jsonb(OLD) ->> 'user_id')::INTEGER;

        INSERT INTO audit_logs (table_name, operation, record_id, old_data, changed_by)
        VALUES (TG_TABLE_NAME, TG_OP, record_id_value, to_jsonb(OLD), changed_by_value);

        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_daily_productions
    AFTER INSERT OR UPDATE OR DELETE ON daily_productions
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('production_id');

CREATE TRIGGER trg_audit_mortalities
    AFTER INSERT OR UPDATE OR DELETE ON mortalities
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('mortality_id');

CREATE TRIGGER trg_audit_food_consumptions
    AFTER INSERT OR UPDATE OR DELETE ON food_consumptions
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('consumption_id');

CREATE TRIGGER trg_audit_treatment_records
    AFTER INSERT OR UPDATE OR DELETE ON treatment_records
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('treatment_id');

CREATE TRIGGER trg_audit_purchases
    AFTER INSERT OR UPDATE OR DELETE ON purchases
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('purchase_id');

CREATE TRIGGER trg_audit_batches
    AFTER INSERT OR UPDATE OR DELETE ON batches
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('id_batch');

CREATE TRIGGER trg_audit_supplies
    AFTER INSERT OR UPDATE OR DELETE ON supplies
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('supply_id');

CREATE TRIGGER trg_audit_users
    AFTER INSERT OR UPDATE OR DELETE ON users
    FOR EACH ROW EXECUTE FUNCTION audit_trigger('user_id');
