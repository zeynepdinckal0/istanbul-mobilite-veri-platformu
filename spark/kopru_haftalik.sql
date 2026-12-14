-- Oturum 6 | Ödev: bir hafta önceyle karşılaştırma
-- Dosya kendi başına çalışır; ikinci çalıştırmada tablo yeniden yazılır.

-- Adım 1. Haftalık karşılaştırma tablosu

CREATE OR REPLACE TABLE lake.gold.kopru_haftalik
USING iceberg
AS
SELECT
    b.kopru,
    b.tarih,
    b.saat,
    b.ort_arac,
    g.ort_arac AS gecen_hafta,
    round(b.ort_arac - g.ort_arac, 1) AS fark
FROM lake.gold.kopru_saatlik b
JOIN lake.gold.kopru_saatlik g
    ON b.kopru = g.kopru
    AND b.saat = g.saat
    AND g.tarih = date_sub(b.tarih, 7);

-- Adım 2. Gece 03.00'te en çok oynayan köprü

SELECT
    kopru,
    round(avg(abs(fark)), 1) AS ort_oynama
FROM lake.gold.kopru_haftalik
WHERE saat = 3
GROUP BY kopru
ORDER BY ort_oynama DESC;

-- Adım 3. Tablo kontrolü

SELECT
    count(*) AS satir,
    count(DISTINCT kopru) AS kopru,
    min(tarih) AS ilk_gun,
    max(tarih) AS son_gun
FROM lake.gold.kopru_haftalik;

-- Performans notu

-- 1. Spark Adım 1'deki join için hangi stratejiyi seçti?
-- Cevap: BroadcastHashJoin Inner BuildRight. Fiziksel planda
-- BroadcastHashJoin (6) ve BroadcastExchange (5) satırlarında görülür.
-- Sağ taraf broadcast edilerek hash join uygulanmıştır.

-- 2. lake.gold.kopru_haftalik kaç dosyadan oluşuyor?
-- Cevap: 1 dosya. Partition eklemem; 37.226 satırlık bu küçük
-- tablo için partition maliyeti gereksizdir.

-- 3. Bakım ekibi geçen haftanın gece trafiğine hangi köprüde
-- en az güvenebilir?
-- Cevap: Yavuz Sultan Selim Köprüsü. Ortalama mutlak değişim 13.1'dir.
