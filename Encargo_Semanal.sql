-- =============================================================================
-- CASO 1 (PARTE A): Estrategia de Seguridad
-- EJECUTAR COMO: SYSTEM / ADMIN
-- =============================================================================

-- 1. LIMPIEZA PREVIA (En caso de reiniciar)
/*
DROP USER PRY2205_USER1 CASCADE;
DROP USER PRY2205_USER2 CASCADE;
DROP ROLE PRY2205_ROL_D;
DROP ROLE PRY2205_ROL_P;
*/

-- 2. CREACIÓN DE ROLES (Agrupación de privilegios)
-- Rol para el DUEÑO (Owner) del modelo
CREATE ROLE PRY2205_ROL_D;

-- Rol para el PROGRAMADOR (Developer) que consulta
CREATE ROLE PRY2205_ROL_P;

-- 3. ASIGNACIÓN DE PRIVILEGIOS DE SISTEMA A LOS ROLES
-- Nota: Use privilegios granulares en vez de "GRANT DBA" para respetar 
-- el principio de menor privilegio.

-- Privilegios para ROL_D (USER1 - Owner)
-- Requiere: Crear tablas, vistas, índices y sinónimos (públicos y privados)
GRANT CREATE SESSION TO PRY2205_ROL_D;
GRANT CREATE TABLE TO PRY2205_ROL_D;       -- Permite crear tablas e índices en ellas
GRANT CREATE VIEW TO PRY2205_ROL_D;        -- Permite crear vistas
GRANT CREATE SYNONYM TO PRY2205_ROL_D;     -- Sinónimos privados
GRANT CREATE PUBLIC SYNONYM TO PRY2205_ROL_D; -- Sinónimos públicos
GRANT CREATE SEQUENCE TO PRY2205_ROL_D;    -- Para las PKs autoincrementables

-- Privilegios para ROL_P (USER2 - Developer)
-- Requiere: Crear secuencias, triggers y tablas propias.
GRANT CREATE SESSION TO PRY2205_ROL_P;
GRANT CREATE TABLE TO PRY2205_ROL_P;
GRANT CREATE SEQUENCE TO PRY2205_ROL_P;
GRANT CREATE TRIGGER TO PRY2205_ROL_P;
-- Nota: El acceso a los datos (SELECT) se dará a nivel de objetos más adelante luego de la creacion de los mismos.

-- 4. CREACIÓN DE USUARIOS
-- Se asigna tablespace USERS y cuota para que puedan almacenar objetos.

-- Usuario USER1 (Dueño)
CREATE USER PRY2205_USER1 
IDENTIFIED BY "PRY2205.semana_8"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON USERS;

-- Usuario USER2 (Desarrollador)
CREATE USER PRY2205_USER2 
IDENTIFIED BY "PRY2205.semana_8"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA UNLIMITED ON USERS;

-- 5. ASIGNACIÓN DE ROLES A USUARIOS
GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- Definir los roles por defecto para que se activen al iniciar sesión
ALTER USER PRY2205_USER1 DEFAULT ROLE PRY2205_ROL_D;
ALTER USER PRY2205_USER2 DEFAULT ROLE PRY2205_ROL_P;

-- Confirmación visual
SELECT username, account_status FROM dba_users WHERE username LIKE 'PRY2205%';

-- =============================================================================
-- CASO 1 (PARTE B): ESTRATEGIA DE SEGURIDAD Y OBJETOS (OPTIMIZADA)
-- EJECUTAR COMO: PRY2205_USER1 (Dueño)
-- =============================================================================

-- **************************************************************************
-- ¡IMPORTANTE! 
-- ANTES DE EJECUTAR ESTE SCRIPT, SE DEBE EJECUTAR EL SCRIPT 
-- DE CREACIÓN Y POBLADO DE TABLAS https://ava.duoc.cl/bbcswebdav/xid-9336031_1.
-- DE LO CONTRARIO, LOS SINÓNIMOS Y GRANT FALLARÁN.
-- *************************************************************************

-- 1. ESTRATEGIA PARA USER2 (CASO 2) - PRINCIPIO DE MENOR PRIVILEGIO
-- Regla que aplique: Otorgar acceso solamente a las tablas estrictamente necesarias.

-- Solo sinónimos públicos para las tablas que usa el reporte de Stock (Caso 2)
CREATE OR REPLACE PUBLIC SYNONYM LIBRO FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM EJEMPLAR FOR PRY2205_USER1.EJEMPLAR;
CREATE OR REPLACE PUBLIC SYNONYM PRESTAMO FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM EMPLEADO FOR PRY2205_USER1.EMPLEADO;

-- Solo otorgue permisos sobre estas 4 tablas específicas que son las requeridas para resolucion del caso
GRANT SELECT ON LIBRO TO PRY2205_ROL_P;
GRANT SELECT ON EJEMPLAR TO PRY2205_ROL_P;
GRANT SELECT ON PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON EMPLEADO TO PRY2205_ROL_P;

-- 2. ESTRATEGIA PARA USER1 (CASO 3) - PREPARACIÓN DE VISTAS
-- Sinónimos PRIVADOS (visibles solo para el dueño) para todas las tablas 
-- que usaremos en la vista de multas del Caso 3.

CREATE OR REPLACE SYNONYM SYN_PRESTAMO FOR PRESTAMO;
CREATE OR REPLACE SYNONYM SYN_ALUMNO   FOR ALUMNO;
CREATE OR REPLACE SYNONYM SYN_CARRERA  FOR CARRERA;
CREATE OR REPLACE SYNONYM SYN_LIBRO    FOR LIBRO;
CREATE OR REPLACE SYNONYM SYN_EJEMPLAR FOR EJEMPLAR;
CREATE OR REPLACE SYNONYM SYN_REBAJA   FOR REBAJA_MULTA;

COMMIT;

-- =========================================================
-- EJECUTAR COMO: PRY2205_USER2 (Desarrollador)
-- Caso 2: Informe Control Stock (FILTRO POR AÑO COMPLETO)
-- =========================================================

-- 1. Limpieza
DROP SEQUENCE SEQ_CONTROL_STOCK;
DROP TABLE CONTROL_STOCK_LIBROS;

-- 2. Secuencia
CREATE SEQUENCE SEQ_CONTROL_STOCK
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

-- 3. Tabla
CREATE TABLE CONTROL_STOCK_LIBROS (
    ID_CONTROL NUMBER(10),
    LIBRO_ID NUMBER(5),
    NOMBRE_LIBRO VARCHAR2(70),
    TOTAL_EJEMPLARES NUMBER(5),
    EN_PRESTAMO NUMBER(5),
    DISPONIBLES NUMBER(5),
    PORCENTAJE_PRESTAMO VARCHAR2(10), 
    STOCK_CRITICO VARCHAR2(1)
);

-- 4. Insertar Datos
INSERT INTO CONTROL_STOCK_LIBROS
SELECT 
    SEQ_CONTROL_STOCK.NEXTVAL AS ID_CONTROL,
    vista_agrupada.* 
FROM (
    SELECT 
        l.libroid AS LIBRO_ID,
        l.nombre_libro AS NOMBRE_LIBRO,
        
        -- A. Total Ejemplares (Inventario Total del libro)
        COUNT(DISTINCT e.libroid || '-' || e.ejemplarid) AS TOTAL_EJEMPLARES,
        
        -- B. En Préstamo (Solo los que cumplen AÑO y empleados)
        COUNT(p.prestamoid) AS EN_PRESTAMO,
        
        -- C. Disponibles (Total - Prestados)
        (COUNT(DISTINCT e.libroid || '-' || e.ejemplarid) - COUNT(p.prestamoid)) AS DISPONIBLES,
        
        -- D. Porcentaje (Formato entero o decimal con coma)
        CASE 
            WHEN MOD(ROUND((COUNT(p.prestamoid) / NULLIF(COUNT(DISTINCT e.libroid || '-' || e.ejemplarid),0)) * 100, 2), 1) = 0 
            THEN TO_CHAR(ROUND((COUNT(p.prestamoid) / NULLIF(COUNT(DISTINCT e.libroid || '-' || e.ejemplarid),0)) * 100, 2), 'FM999G990')
            ELSE TO_CHAR(ROUND((COUNT(p.prestamoid) / NULLIF(COUNT(DISTINCT e.libroid || '-' || e.ejemplarid),0)) * 100, 2), 'FM999G990D99')
        END AS PORCENTAJE_PRESTAMO,
        
        -- E. Stock Crítico
        -- NOTA PARA REVISIÓN: Existe una discrepancia entre enunciado e imagen.
        -- Enunciado: Si > 2 disponibles, asignar 'S' (Suficiente).
        -- Imagen: Muestra 'S' en items con 1 disponible (lo cual contradice 'Suficiente').
        -- DECISIÓN: Decidi respetar estrictamente la regla de negocio escrita en el enunciado.
        CASE 
            WHEN (COUNT(DISTINCT e.libroid || '-' || e.ejemplarid) - COUNT(p.prestamoid)) > 2 THEN 'S'
            ELSE 'N'
        END AS STOCK_CRITICO

    FROM LIBRO l
        JOIN EJEMPLAR e ON l.libroid = e.libroid
        -- Left Join: Traemos préstamos del AÑO COMPLETO (-2 años)
        LEFT JOIN PRESTAMO p ON e.ejemplarid = p.ejemplarid 
                             AND e.libroid = p.libroid
            AND TO_CHAR(p.fecha_inicio, 'YYYY') = TO_CHAR(ADD_MONTHS(SYSDATE, -24), 'YYYY')
            AND p.empleadoid IN (150, 180, 190)
            
    GROUP BY l.libroid, l.nombre_libro
    
    -- Filtrado para que solo aparezcan libros con actividad
    HAVING COUNT(p.prestamoid) > 0
    
    ORDER BY l.libroid
) vista_agrupada;

COMMIT;

-- Validación Visual
SELECT * FROM CONTROL_STOCK_LIBROS ORDER BY LIBRO_ID;

-- =============================================================================
-- EJECUTAR COMO: PRY2205_USER1 (Dueño)
-- Caso 3: Optimización de sentencias SQL
-- =============================================================================

-- -----------------------------------------------------------------------------
-- CASO 3.1: CREACIÓN DE VISTA DE DETALLE DE MULTAS
-- -----------------------------------------------------------------------------

CREATE OR REPLACE VIEW VW_DETALLE_MULTAS AS
SELECT
    -- 1. Identificación del Préstamo y Alumno
    p.prestamoid AS ID_PRESTAMO,
    
    -- NOTA: El enunciado pide "nombre completo", pero la figura 3 muestra 
    -- solo Nombre y Apellido Paterno
    -- En este caso priorice el formato visual de la imagen como solicita el requerimiento (coincidir con el formato).
    -- si no seria INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno)
    INITCAP(a.nombre || ' ' || a.apaterno) AS NOMBRE_ALUMNO,
    c.descripcion AS NOMBRE_CARRERA,
    
    -- 2. Datos del Libro
    l.libroid AS ID_LIBRO,
    TO_CHAR(l.precio, '$999G999') AS VALOR_LIBRO,
    
    -- 3. Fechas Relevantes
    TO_CHAR(p.fecha_termino, 'DD/MM/YYYY') AS FECHA_TERMINO,
    TO_CHAR(p.fecha_entrega, 'DD/MM/YYYY') AS FECHA_ENTREGA,
    
    -- 4. Cálculo de Días de Atraso
    (p.fecha_entrega - p.fecha_termino) AS DIAS_ATRASO,
    
    -- 5. Valor Multa Bruta (3% del valor del libro por cada día de atraso)
    TO_CHAR(
        ROUND((p.fecha_entrega - p.fecha_termino) * (l.precio * 0.03), 0)
    , '$999G999') AS VALOR_MULTA,
    
    -- 6. Porcentaje de Rebaja (Visualización)
    -- Se divide por 100 para mostrar formato decimal (ejemplo: 0,07)
    NVL(rm.porc_rebaja_multa, 0) / 100 AS PORCENTAJE_REBAJA_MULTA,
    
    -- 7. Valor Rebajado (Monto Final a Pagar)
    -- Formula: Multa Bruta * (1 - Porcentaje de Descuento)
    TO_CHAR(
        ROUND(
            (ROUND((p.fecha_entrega - p.fecha_termino) * (l.precio * 0.03), 0)) * (1 - (NVL(rm.porc_rebaja_multa, 0) / 100))
        , 0)
    , '$999G999') AS VALOR_REBAJADO

-- Uso de SINÓNIMOS PRIVADOS
FROM SYN_PRESTAMO p
    JOIN SYN_ALUMNO a ON p.alumnoid = a.alumnoid
    JOIN SYN_CARRERA c ON a.carreraid = c.carreraid
    JOIN SYN_EJEMPLAR e ON p.ejemplarid = e.ejemplarid AND p.libroid = e.libroid
    JOIN SYN_LIBRO l ON e.libroid = l.libroid
    -- LEFT JOIN con tabla de Rebajas para obtener el % dinámicamente según la carrera en lugar de hardcodear
    LEFT JOIN SYN_REBAJA rm ON c.carreraid = rm.carreraid

WHERE p.fecha_entrega > p.fecha_termino -- Solo préstamos con atraso efectivo
  -- Filtro Dinámico: Préstamos que debían terminar hace 2 años exactos (Año completo)
  AND TO_CHAR(p.fecha_termino, 'YYYY') = TO_CHAR(ADD_MONTHS(SYSDATE, -24), 'YYYY')

ORDER BY p.fecha_entrega DESC;

-- -----------------------------------------------------------------------------
-- CASO 3.2: CREACIÓN DE ÍNDICES (OPTIMIZACIÓN DE RENDIMIENTO)
-- -----------------------------------------------------------------------------

-- A. Índice Principal (Fechas)
CREATE INDEX IDX_PRESTAMO_FECHAS_MULTA 
ON PRESTAMO (FECHA_TERMINO, FECHA_ENTREGA);

-- B. Índices de Soporte (Joins)
CREATE INDEX IDX_PRESTAMO_ALUMNO ON PRESTAMO(ALUMNOID);
CREATE INDEX IDX_ALUMNO_CARRERA  ON ALUMNO(CARRERAID);


-- =============================================================================
-- VALIDACIÓN DEL REPORTE
-- =============================================================================
SELECT * FROM VW_DETALLE_MULTAS;