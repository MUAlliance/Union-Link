DO $install$
DECLARE ds text:=current_schema(); az text:=CASE WHEN current_schema()='public' THEN 'authz' ELSE current_schema()||'_authz' END;
BEGIN
EXECUTE format('ALTER TABLE %I."LauncherAuthProvider" DROP CONSTRAINT "LauncherAuthProvider_adapter_check"',ds);
EXECUTE format('ALTER TABLE %I."LauncherAuthProvider" ADD CONSTRAINT launcher_provider_adapter CHECK (adapter IN (''MUA_YGGC_ONLINE_V1'',''RENATUS_SESSION_ONLINE_V1''))',ds);
EXECUTE replace(replace($ddl$
CREATE OR REPLACE FUNCTION __auth__.union_apply_launcher_providers(payload JSONB,lease UUID) RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER
 SET search_path=pg_catalog,__data__,__auth__,pg_temp AS $$
DECLARE item JSONB; s "UnionSkinSite"; o "Organization"; state "UnionSyncState"; root TEXT; selected_adapter TEXT; n INTEGER:=0; BEGIN
 PERFORM pg_advisory_xact_lock(731402,1);
 SELECT * INTO state FROM "UnionSyncState" WHERE id='union' AND "leaseToken"=lease AND "leaseUntil">clock_timestamp();
 IF NOT FOUND THEN RAISE insufficient_privilege; END IF;
 IF jsonb_typeof(payload)<>'array' OR jsonb_array_length(payload)>1000 THEN RAISE insufficient_privilege; END IF;
 FOR item IN SELECT * FROM jsonb_array_elements(payload) LOOP
  SELECT * INTO s FROM "UnionSkinSite" WHERE code=item->>'code';
  IF NOT FOUND OR NOT s.enabled OR (s."managedBySync" AND NOT s."upstreamPresent") THEN CONTINUE; END IF;
  SELECT * INTO o FROM "Organization" WHERE id=s."organizationId";
  IF NOT __auth__.launcher_root_allowed(o."launcherLoginEnabled",o."launcherLoginOverrides",s.code,item->>'bsRoot') OR o."archivedAt" IS NOT NULL THEN CONTINUE; END IF;
  IF item->>'organizationId' IS NOT NULL THEN
   IF o.id::text<>item->>'organizationId' OR o."launcherLoginRevision"<>(item->>'organizationRevision')::integer
    OR s.revision<>(item->>'siteRevision')::integer THEN CONTINUE; END IF;
  ELSE
   IF o."createdAt"<state."attemptedAt" OR o."launcherLoginRevision"<>0
    OR NOT coalesce((SELECT "autoAuthorizeNewOrganizations" AND "unionAuthorizationRevision"=(item->>'settingsRevision')::integer FROM "PlatformSettings" WHERE id='platform'),false) THEN CONTINUE; END IF;
  END IF;
  IF NOT (item->>'bsRoot'=s."bsRoot" OR item->>'bsRoot'=ANY(s."bsRootAliases")) THEN CONTINUE; END IF;
  root:=item->>'authApiRoot';
  IF root IS NULL OR length(root)>2048 OR root !~ '^https://' OR root ~ '[[:space:]?#@]' THEN RAISE insufficient_privilege; END IF;
  selected_adapter:=coalesce(item->>'adapter','MUA_YGGC_ONLINE_V1');
  IF selected_adapter NOT IN ('MUA_YGGC_ONLINE_V1','RENATUS_SESSION_ONLINE_V1') THEN RAISE insufficient_privilege; END IF;
  INSERT INTO "LauncherAuthProvider"(id,"siteCode","displayName","bsRoot","authApiRoot",adapter,enabled,revision,"siteRevision","verificationNote","verifiedById","managedByOrganization","updatedAt")
   VALUES(gen_random_uuid(),s.code,o."displayName",item->>'bsRoot',root,selected_adapter,true,1,s.revision,
    'Organization authorized launcher access; ALI metadata discovered. Game-token identity verification is still required; no end-to-end acceptance is asserted.',NULL,true,clock_timestamp())
   ON CONFLICT ("siteCode","bsRoot") DO UPDATE SET "displayName"=excluded."displayName","authApiRoot"=excluded."authApiRoot",adapter=excluded.adapter,enabled=true,
    "siteRevision"=excluded."siteRevision","verifiedAt"=clock_timestamp(),"updatedAt"=clock_timestamp(),
    revision="LauncherAuthProvider".revision+CASE WHEN "LauncherAuthProvider"."authApiRoot"<>excluded."authApiRoot"
      OR "LauncherAuthProvider".adapter<>excluded.adapter
      OR "LauncherAuthProvider"."siteRevision"<>excluded."siteRevision" OR NOT "LauncherAuthProvider".enabled THEN 1 ELSE 0 END
   WHERE "LauncherAuthProvider"."managedByOrganization";
  n:=n+1;
 END LOOP;
 RETURN n;
END $$;
$ddl$,'__data__',quote_ident(ds)),'__auth__',quote_ident(az));
END $install$;
