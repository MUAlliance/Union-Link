DO $install$
DECLARE ds text:=current_schema(); az text:=CASE WHEN current_schema()='public' THEN 'authz' ELSE current_schema()||'_authz' END;
BEGIN
EXECUTE replace(replace($ddl$
-- A new server cannot be authorized by its ID before the row exists.
CREATE POLICY web_server_register ON __data__."Server" FOR INSERT TO mua_web WITH CHECK (
 __auth__.panel() AND __auth__.org_permission("organizationId",'ORG_EDIT')
 AND EXISTS(SELECT 1 FROM __data__."Organization" o WHERE o.id="organizationId" AND o."archivedAt" IS NULL)
 AND "isListed"=false AND "sortOrder"=0 AND "archivedAt" IS NULL);

CREATE OR REPLACE FUNCTION __auth__.guard_server_display() RETURNS trigger LANGUAGE plpgsql
 SET search_path=pg_catalog,__data__,__auth__,pg_temp AS $$ BEGIN
 IF TG_OP='UPDATE' THEN
   IF (NEW."displayMode",NEW."displayStartsAt",NEW."displayEndsAt") IS NOT DISTINCT FROM
      (OLD."displayMode",OLD."displayStartsAt",OLD."displayEndsAt") THEN RETURN NEW; END IF;
   IF __auth__.maintenance() OR __auth__.super_panel() OR __auth__.server_permission(OLD."serverId",'SERVER_EDIT') THEN RETURN NEW; END IF;
 ELSE
   IF NEW."displayMode"='PERMANENT' AND NEW."displayStartsAt" IS NULL AND NEW."displayEndsAt" IS NULL THEN RETURN NEW; END IF;
   IF __auth__.maintenance() OR __auth__.super_panel() OR
      (__auth__.panel() AND __auth__.org_permission(NEW."organizationId",'ORG_EDIT')) THEN RETURN NEW; END IF;
 END IF;
 RAISE insufficient_privilege;
END $$;
$ddl$,'__data__',quote_ident(ds)),'__auth__',quote_ident(az));
END $install$;
