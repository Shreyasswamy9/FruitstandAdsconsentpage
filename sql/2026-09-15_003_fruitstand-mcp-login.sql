begin;
create role fruitstand_mcp
  login inherit nosuperuser nocreatedb nocreaterole noreplication nobypassrls
  password 'REPLACE_WITH_YOUR_NEW_PASSWORD'
  in role fruitstand_ai_reader;
grant connect on database postgres to fruitstand_mcp;
alter role fruitstand_mcp set default_transaction_read_only = on;
alter role fruitstand_mcp set statement_timeout = '15s';
commit;
