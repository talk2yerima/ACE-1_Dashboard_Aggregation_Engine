-- Raw vs deduplicated totals per EDCT data element (same scope as edct_query.sql). Diagnostic only.
-- NOTE: since Nov 2026 the engine (edct_query.sql) sums all rows and drops only exact sync
-- duplicates (identical row saved in the same second) — i.e. close to "Raw value".
-- "Dedup" = the OLD engine logic: latest row (UpdatedAt, Id) per DataElement x Facility x Sex x AgeGroup x CategoryCombo x ReportingDate.
-- "Dedup by clinic/spoke" = same, but AdditionalOption (clinic) and SpokeId kept separate.
WITH params AS (
    SELECT DATE '2026-10-01' AS start_date,   -- change the period here
           DATE '2026-11-20' AS end_date
),
raw AS (
    SELECT a.*
    FROM public."Addons" a, params p
    WHERE (a."DataElementId" IN ('y1C9SlSiZhQ','uXsX7BTOuPa','U3buuLpx4pV','W47dKBCOu3Q','U1u8KRnRN3o',
                                 'unXz0P5Fyad','wQAwmcMTaBw','sGypnO741EM','x6yYzcbQrSu','mC5eo9Ouku0')
           OR a."EntryPoint" IN ('EWS','NHMIS','NHMIS Addendum'))
      AND a."ReportingDate" >= p.start_date
      AND a."ReportingDate" <  p.end_date + 1
),
dedup AS (
    SELECT DISTINCT ON ("DataElementId","State","Facility","Datim","Sex","AgeGroup","CategoryComboId","ReportingDate")
           "DataElementId","Value"
    FROM raw
    ORDER BY "DataElementId","State","Facility","Datim","Sex","AgeGroup","CategoryComboId","ReportingDate",
             "UpdatedAt" DESC,"Id" DESC
),
dedup_clinic AS (
    SELECT DISTINCT ON ("DataElementId","State","Facility","Datim",COALESCE("SpokeId",''),COALESCE("AdditionalOption",''),
                        "Sex","AgeGroup","CategoryComboId","ReportingDate")
           "DataElementId","Value"
    FROM raw
    ORDER BY "DataElementId","State","Facility","Datim",COALESCE("SpokeId",''),COALESCE("AdditionalOption",''),
             "Sex","AgeGroup","CategoryComboId","ReportingDate","UpdatedAt" DESC,"Id" DESC
),
r AS (SELECT "DataElementId", MIN("EntryPoint") AS "EntryPoint", MIN("Section") AS "Section",
             COUNT(*) AS raw_rows, SUM("Value") AS raw_value, COUNT(DISTINCT "Datim") AS facilities
      FROM raw GROUP BY "DataElementId"),
d AS (SELECT "DataElementId", COUNT(*) AS dedup_rows, SUM("Value") AS dedup_value FROM dedup GROUP BY 1),
c AS (SELECT "DataElementId", SUM("Value") AS dedup_clinic_value FROM dedup_clinic GROUP BY 1)
SELECT r."EntryPoint", r."DataElementId", r."Section", r.facilities AS "Facilities",
       r.raw_rows AS "Raw rows", d.dedup_rows AS "Dedup rows",
       r.raw_value AS "Raw value", d.dedup_value AS "Dedup value",
       r.raw_value - d.dedup_value AS "Removed by dedup",
       ROUND(100.0 * (r.raw_value - d.dedup_value) / NULLIF(r.raw_value,0), 1) AS "% removed",
       c.dedup_clinic_value AS "Dedup by clinic/spoke value"
FROM r JOIN d USING ("DataElementId") JOIN c USING ("DataElementId")
ORDER BY r."EntryPoint", r."Section";
