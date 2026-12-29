-- Insurance & benefits: let a customer attach front/back photos of their health
-- card. Images live in the PRIVATE pharmacy-rx bucket under
-- <uid>/insurance/<insurance_id>/<side>_<uuid>.jpg (same RLS as rx documents);
-- we store only the storage path here.
ALTER TABLE pharmacy_patient_insurance
  ADD COLUMN IF NOT EXISTS front_image_path text,
  ADD COLUMN IF NOT EXISTS back_image_path  text;

NOTIFY pgrst, 'reload schema';
