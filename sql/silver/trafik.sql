
.pager off

-- 1. API verilerinin tipli görünümü
CREATE OR REPLACE VIEW trafik_api AS
SELECT r.DATE_TIME::TIMESTAMP AS DATE_TIME,
       r.GEOHASH,
       r.LATITUDE::DOUBLE AS LATITUDE,
       r.LONGITUDE::DOUBLE AS LONGITUDE,
       r.MINIMUM_SPEED::BIGINT AS MINIMUM_SPEED,
       r.MAXIMUM_SPEED::BIGINT AS MAXIMUM_SPEED,
       r.AVERAGE_SPEED::BIGINT AS AVERAGE_SPEED,
       r.NUMBER_OF_VEHICLES::BIGINT AS NUMBER_OF_VEHICLES,
       parse_filename(filename) AS _kaynak_dosya,
       strptime(left(parse_filename(filename), 16), '%Y-%m-%dT%H-%M') AS _cekim_zamani
FROM (
    SELECT unnest(result.records) AS r, filename
    FROM read_json('veri/api/trafik_1_subat/*.json', filename = true)
    UNION ALL
    SELECT unnest(result.records) AS r, filename
    FROM read_json('veri/api/trafik_2_subat/*.json', filename = true)
);

-- 2. Silver tablosu
CREATE TABLE IF NOT EXISTS lake.silver.trafik (
    DATE_TIME TIMESTAMP,
    GEOHASH VARCHAR,
    LATITUDE DOUBLE,
    LONGITUDE DOUBLE,
    MINIMUM_SPEED BIGINT,
    MAXIMUM_SPEED BIGINT,
    AVERAGE_SPEED BIGINT,
    NUMBER_OF_VEHICLES BIGINT,
    _kaynak_dosya VARCHAR,
    _cekim_zamani TIMESTAMP
)
PARTITIONED BY (month(DATE_TIME));

-- 3. Ocak verilerini Bronze katmanından aktar
MERGE INTO lake.silver.trafik AS h
USING (
    SELECT DATE_TIME, GEOHASH, LATITUDE, LONGITUDE,
           MINIMUM_SPEED, MAXIMUM_SPEED, AVERAGE_SPEED,
           NUMBER_OF_VEHICLES, _kaynak_dosya,
           _yukleme_zamani::TIMESTAMP AS _cekim_zamani
    FROM lake.bronze.trafik
    WHERE DATE_TIME >= TIMESTAMP '2024-01-01'
      AND DATE_TIME < TIMESTAMP '2024-02-01'
) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- 4. API verilerini en güncel çekime göre aktar
MERGE INTO lake.silver.trafik AS h
USING (
    SELECT *
    FROM trafik_api
    QUALIFY row_number() OVER (
        PARTITION BY DATE_TIME, GEOHASH
        ORDER BY _cekim_zamani DESC
    ) = 1
) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- 5. Günlük kontrol
SELECT DATE_TIME::DATE AS gun,
       count(*) AS satir,
       sum(NUMBER_OF_VEHICLES) AS arac
FROM lake.silver.trafik
GROUP BY DATE_TIME::DATE
ORDER BY gun;

