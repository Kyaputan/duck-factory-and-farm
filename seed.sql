-- seed.sql
DO $$
DECLARE
    farm_idx INT;
    house_idx INT;
    lot_idx INT := 1;
    lot VARCHAR(50);
    loc VARCHAR(100);
    ins_date DATE;
    
    -- กำหนดเป้าหมายข้อมูล
    stress_tot INT;
    stress_lvl2 INT;
    defect_target_pct FLOAT;
    old_scratch_target_pct FLOAT;
    base_rand FLOAT;
    
    -- สำหรับ loop ตกใจ
    s_idx INT;
    c_idx INT;
    ev_time TIMESTAMP;
    cluster_date DATE;
    base_time TIMESTAMP;
    
    locations VARCHAR[] := ARRAY['ฟาร์ม A', 'ฟาร์ม B', 'ฟาร์ม C', 'ฟาร์ม D', 'ฟาร์ม E', 'ฟาร์ม F', 'ฟาร์ม G', 'ฟาร์ม H', 'ฟาร์ม I', 'ฟาร์ม J'];
    plates VARCHAR[] := ARRAY['กข-1234', 'มค-5678', 'นร-9012', 'รย-3456', 'บย-7890', 'ชน-1122', 'จท-3344', 'ฉช-5566', 'สก-7788', 'ปจ-9900'];
BEGIN
    -- เคลียร์ข้อมูลเก่า
    TRUNCATE factory_duck_scratch_bruise, farm_stress_events, farm_entry_logs RESTART IDENTITY CASCADE;

    -- 10 ฟาร์ม (locations)
    FOR farm_idx IN 1..10 LOOP
        loc := locations[farm_idx];
        
        -- แต่ละฟาร์มมี 50 เล้า
        FOR house_idx IN 1..50 LOOP
            lot := 'LOT-2026-' || LPAD(lot_idx::text, 3, '0');
            ins_date := '2026-03-15'::DATE + (farm_idx * 2) + (house_idx % 3); -- กระจายวันตรวจ
            
            -- Insert farm entry log (location = farm name)
            INSERT INTO farm_entry_logs (lot_code, location, total_weight, created_at)
            VALUES (lot, loc, 30000.00 + (random() * 5000.00), (ins_date - 1)::timestamp + '18:00:00'::interval);
            
            -- คำนวณช่วง Stress Events ให้อยู่ในช่วง 2,500 - 3,500
            -- โดยให้ไล่ระดับตาม house_idx (1 ถึง 50) เพื่อให้ทุกฟาร์มมีการกระจายตัวของข้อมูลครบทุกช่วง
            stress_tot := 2500 + ((house_idx - 1) * 20) + (random() * 8)::INT; -- 2500 ถึง ~3500
            
            -- คำนวณ level 2 (severe_count) ให้ค่อยๆ ไต่ขึ้นเป็นขั้นบันไดอย่างราบรื่น
            -- house_idx 1-25 (Low/Medium Severe): ค่อยๆ เพิ่มจาก 0 ถึง 50 ครั้ง
            -- house_idx 26-50 (High Severe): ค่อยๆ เพิ่มจาก 50 ถึง 280 ครั้ง
            IF house_idx <= 25 THEN
                stress_lvl2 := ((house_idx - 1)::float / 24.0 * 50.0)::INT; -- 0 ถึง 50
            ELSE
                stress_lvl2 := 50 + (((house_idx - 26)::float / 24.0) * 230.0)::INT; -- 50 ถึง 280
            END IF;
            
            -- ปรับสัดส่วนการชำรุด (% defect) ตามเงื่อนไขของ Stress:
            -- ที่ 2500 -> 20-25%
            -- ที่ 3200 -> 35-40%
            -- ที่ 3500 -> 37-43%
            base_rand := random();
            IF stress_tot <= 3200 THEN
                defect_target_pct := 0.20 + (base_rand * 0.05) + ((stress_tot - 2500)::float / 700.0) * 0.15;
            ELSE
                defect_target_pct := 0.35 + (base_rand * 0.05) + ((stress_tot - 3200)::float / 300.0) * (0.02 + base_rand * 0.01);
            END IF;
            
            -- สัดส่วน old_scratch ในตัวที่ชำรุด ค่อยๆ เพิ่มขึ้นตามระดับความเครียด
            -- จาก 20% ถึง 60%
            old_scratch_target_pct := 0.20 + (stress_lvl2::float / 300.0) * 0.40;
            
            -- Insert Level 2 events (เป็นคลัสเตอร์ตอนกลางคืน 20:00 - 23:00)
            IF stress_lvl2 > 0 THEN
                FOR c_idx IN 1..stress_lvl2 LOOP
                    cluster_date := (ins_date - 42) + (random() * 41)::INT;
                    base_time := cluster_date::timestamp + '20:00:00'::interval + (random() * 120)::INT * '1 minute'::interval;
                    
                    -- สร้าง Level 1 นำหน้า 3 ครั้ง
                    INSERT INTO farm_stress_events (lot_code, event_time, stress_level, notes)
                    VALUES (lot, base_time + '5 minute'::interval, 1, 'Agitation buildup');
                    INSERT INTO farm_stress_events (lot_code, event_time, stress_level, notes)
                    VALUES (lot, base_time + '15 minute'::interval, 1, 'Agitation buildup');
                    INSERT INTO farm_stress_events (lot_code, event_time, stress_level, notes)
                    VALUES (lot, base_time + '28 minute'::interval, 1, 'Agitation buildup');
                    
                    -- Level 2 Escalation
                    INSERT INTO farm_stress_events (lot_code, event_time, stress_level, notes)
                    VALUES (lot, base_time + '35 minute'::interval, 2, 'Panic detected - Level 2 escalation');
                END LOOP;
            END IF;
            
            -- Insert Level 1 แบบกระจายตัวทั่วไป
            -- stress_lvl1_needed = stress_tot - (stress_lvl2 * 4)
            -- ป้องกันกรณีค่าติดลบ
            FOR s_idx IN 1..GREATEST(10, stress_tot - (stress_lvl2 * 4)) LOOP
                ev_time := (ins_date - 42)::timestamp + (random() * 41 * 24 * 60)::INT * '1 minute'::interval;
                INSERT INTO farm_stress_events (lot_code, event_time, stress_level, notes)
                VALUES (lot, ev_time, 1, 'Minor movement detected');
            END LOOP;

            -- สุ่มเป็ด 10,000 ตัวต่อเล้า
            INSERT INTO factory_duck_scratch_bruise (
                lot_code, sub_lot_code, license_plate, duck_sequence, inspection_date, 
                old_scratch, new_scratch, pink_bruise, dark_bruise
            )
            SELECT 
                lot,
                lot || '-' || LPAD(((seq - 1) / 2000 + 1)::text, 2, '0') AS sub_lot_code,
                plates[((seq - 1) / 2000) % 10 + 1] AS license_plate,
                seq AS duck_sequence,
                ins_date AS inspection_date,
                -- old_scratch
                CASE 
                    WHEN random() < defect_target_pct AND random() < old_scratch_target_pct THEN 1 
                    ELSE 0 
                END AS old_scratch,
                -- new_scratch
                CASE 
                    WHEN random() < defect_target_pct AND random() >= old_scratch_target_pct AND random() < 0.4 THEN 1 
                    ELSE 0 
                END AS new_scratch,
                -- pink_bruise
                CASE 
                    WHEN random() < defect_target_pct AND random() >= old_scratch_target_pct AND random() >= 0.4 AND random() < 0.7 THEN 1 
                    ELSE 0 
                END AS pink_bruise,
                -- dark_bruise
                CASE 
                    WHEN random() < defect_target_pct AND random() >= old_scratch_target_pct AND random() >= 0.7 THEN 1 
                    ELSE 0 
                END AS dark_bruise
            FROM generate_series(1, 10000) AS seq;
            
            lot_idx := lot_idx + 1;
        END LOOP;
    END LOOP;
END $$;
