DO $install$
DECLARE ds text:=current_schema(); az text:=CASE WHEN current_schema()='public' THEN 'authz' ELSE current_schema()||'_authz' END;
BEGIN
EXECUTE replace(replace($ddl$
-- INSERT RETURNING also checks SELECT policies before the new row is visible
-- to the STABLE server_permission lookup. Check its organization directly.
CREATE POLICY web_server_organization_admin_read ON __data__."Server" FOR SELECT TO mua_web
 USING (__auth__.panel() AND __auth__.org_permission("organizationId",'ORG_EDIT'));
$ddl$,'__data__',quote_ident(ds)),'__auth__',quote_ident(az));
END $install$;
