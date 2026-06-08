CREATE TABLE farm_entry_logs (
    id SERIAL PRIMARY KEY,
    lot_code VARCHAR(50) UNIQUE NOT NULL,
    location VARCHAR(100) NOT NULL,
    total_weight NUMERIC(10, 2) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE farm_stress_events (
    id SERIAL PRIMARY KEY,
    lot_code VARCHAR(50) NOT NULL,
    event_time TIMESTAMP NOT NULL,
    stress_level INT NOT NULL CHECK (stress_level IN (1, 2)),
    notes TEXT
);

CREATE TABLE factory_duck_scratch_bruise (
    id SERIAL PRIMARY KEY,
    lot_code VARCHAR(50) NOT NULL,
    sub_lot_code VARCHAR(50) NOT NULL,
    license_plate VARCHAR(50) NOT NULL,
    duck_sequence INT NOT NULL,
    inspection_date DATE NOT NULL,
    old_scratch INT DEFAULT 0,
    new_scratch INT DEFAULT 0,
    pink_bruise INT DEFAULT 0,
    dark_bruise INT DEFAULT 0
);

-- Indexing for performance
CREATE INDEX idx_farm_stress_events_lot_code ON farm_stress_events(lot_code);
CREATE INDEX idx_factory_duck_scratch_bruise_lot_code ON factory_duck_scratch_bruise(lot_code);
