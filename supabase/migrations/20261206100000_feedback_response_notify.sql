-- Let customers see (and be told about) admin replies to their Rate & Feedback.
--
-- app_feedback.admin_response already exists and customers can already SELECT
-- their own rows (feedback_select policy), but nothing told them a reply had
-- arrived. This adds responded_at and a trigger that, whenever an admin sets or
-- changes the reply, stamps the time and drops a 'feedback_response'
-- notification for the customer. Inserting into notifications fires the
-- existing trg_notification_push_fcm trigger, which sends the push.

ALTER TABLE public.app_feedback
  ADD COLUMN IF NOT EXISTS responded_at timestamptz;

CREATE OR REPLACE FUNCTION public.app_feedback_on_response()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  _reply text := btrim(COALESCE(NEW.admin_response, ''));
BEGIN
  IF _reply = '' OR NEW.admin_response IS NOT DISTINCT FROM OLD.admin_response THEN
    RETURN NEW;
  END IF;

  NEW.responded_at := now();

  INSERT INTO public.notifications (user_id, type, title, body, data)
  VALUES (
    NEW.user_id,
    'feedback_response',
    'We replied to your feedback',
    CASE WHEN length(_reply) > 140 THEN left(_reply, 137) || '...' ELSE _reply END,
    jsonb_build_object('feedback_id', NEW.id::text)
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_app_feedback_on_response ON public.app_feedback;
CREATE TRIGGER trg_app_feedback_on_response
  BEFORE UPDATE OF admin_response ON public.app_feedback
  FOR EACH ROW EXECUTE FUNCTION public.app_feedback_on_response();

NOTIFY pgrst, 'reload schema';
