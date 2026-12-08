-- Uji migrasi 202612040001_pos di database Supabase sungguhan, tanpa jejak:
-- semua dijalankan dalam satu transaksi yang di-ROLLBACK di akhir.
-- Gagal = error "FAIL: ...". Lulus = baris terakhir "SEMUA LULUS".
-- Untuk uji kering sebelum migrasi: tempel isi migrasi di tempat penanda.

begin;

-- <<MIGRATION>>

-- Dua user sementara (trigger membuat profil dan pos awal).
insert into auth.users (id, aud, role, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'authenticated', 'authenticated', 'pos-test-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000000b2', 'authenticated', 'authenticated', 'pos-test-b@example.invalid');

create temp table t (k text primary key, v bigint) on commit drop;
grant all on t to authenticated;

do $$ begin
  if (select count(*) from pos where user_id = '00000000-0000-4000-8000-0000000000a1') <> 3
  then raise exception 'FAIL: user baru tidak punya tepat 3 pos'; end if;
  if exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace
             and proname in ('save_transaction', 'saving_transaction', 'spend_from_saving', 'edit_saving_item')
             group by proname having count(*) > 1)
  then raise exception 'FAIL: ada overload ganda'; end if;
  if has_function_privilege('anon', 'public.save_transaction(bigint,bigint,bigint,numeric,date,text,bigint)', 'execute')
  then raise exception 'FAIL: anon bisa memanggil save_transaction'; end if;
end $$;

-- Sebagai user B: catat satu pos miliknya.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000b2","role":"authenticated"}', true);
insert into t select 'pos_b', id from pos where name = 'Keinginan';

-- Sebagai user A.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);

do $$
declare
  v_need bigint := (select id from pos where name = 'Kebutuhan');
  v_want bigint := (select id from pos where name = 'Keinginan');
  v_save bigint := (select id from pos where name = 'Tabungan');
  v_wallet bigint;
  v_food bigint;
  v_salary bigint;
  v_trx bigint;
  v_saving bigint;
  v_rec bigint;
  v_ok boolean;
begin
  if (select count(*) from pos) <> 3 then raise exception 'FAIL: RLS, user A melihat pos user lain'; end if;
  if exists (select 1 from t where k = 'pos_b' and v in (select id from pos)) then raise exception 'FAIL: pos B terlihat'; end if;

  insert into wallets (user_id, name, balance) values (auth.uid(), 'Uji Pos', 100000) returning id into v_wallet;
  insert into categories (user_id, name, is_expense) values (auth.uid(), 'Uji Makan', true) returning id into v_food;
  insert into categories (user_id, name, is_expense) values (auth.uid(), 'Uji Gaji', false) returning id into v_salary;

  -- Transaksi dengan pos, dan tanpa argumen pos.
  v_trx := save_transaction(null, v_food, v_wallet, 30000, current_date, 'a', v_want);
  if (select pos_id from transactions where id = v_trx) is distinct from v_want then raise exception 'FAIL: pos transaksi tidak tersimpan'; end if;
  if (select balance from wallets where id = v_wallet) <> 70000 then raise exception 'FAIL: saldo setelah transaksi berpos'; end if;
  perform save_transaction(null, v_food, v_wallet, 10000, current_date, 'b');
  if (select balance from wallets where id = v_wallet) <> 60000 then raise exception 'FAIL: saldo tanpa pos'; end if;

  -- Sunting: ganti pos, lalu kosongkan.
  perform save_transaction(v_trx, v_food, v_wallet, 30000, current_date, 'a', v_need);
  if (select pos_id from transactions where id = v_trx) is distinct from v_need then raise exception 'FAIL: ganti pos'; end if;
  perform save_transaction(v_trx, v_food, v_wallet, 30000, current_date, 'a', null);
  if (select pos_id from transactions where id = v_trx) is not null then raise exception 'FAIL: kosongkan pos'; end if;

  -- Pemasukan: pos dibuang.
  v_trx := save_transaction(null, v_salary, v_wallet, 5000, current_date, 'gaji', v_need);
  if (select pos_id from transactions where id = v_trx) is not null then raise exception 'FAIL: pemasukan berpos'; end if;

  -- Pos Menabung di transaksi: ditolak. Pos user lain: null.
  begin
    perform save_transaction(null, v_food, v_wallet, 1000, current_date, 'x', v_save);
    v_ok := false;
  exception when raise_exception then v_ok := true;
  end;
  if not v_ok then raise exception 'FAIL: pos Menabung diterima di transaksi'; end if;
  v_trx := save_transaction(null, v_food, v_wallet, 1000, current_date, 'x', (select v from t where k = 'pos_b'));
  if (select pos_id from transactions where id = v_trx) is not null then raise exception 'FAIL: pos user lain tersimpan'; end if;

  -- Insert langsung dengan pos user lain: ditolak trigger.
  begin
    insert into transactions (user_id, category_id, amount, pos_id) values (auth.uid(), v_food, 1, (select v from t where k = 'pos_b'));
    v_ok := false;
  exception when others then v_ok := true;
  end;
  if not v_ok then raise exception 'FAIL: insert langsung dengan pos user lain'; end if;

  -- Tabungan: setor 600 rb, ambil 200 rb, dengan pos → 400 rb.
  update wallets set balance = 1000000 where id = v_wallet;
  v_saving := saving_transaction(true, 'Uji Liburan', 600000, v_wallet, null, null, current_date, v_save);
  perform saving_transaction(false, 'Uji Liburan', 200000, v_wallet, null, null, current_date, v_save);
  if (select sum(amount) from savings where pos_id = v_save) <> 400000 then raise exception 'FAIL: terkumpul pos'; end if;
  if (select entry_date from savings where id = v_saving) <> current_date then raise exception 'FAIL: entry_date'; end if;
  if (select balance from wallets where id = v_wallet) <> 600000 then raise exception 'FAIL: saldo dompet setelah setor/ambil'; end if;

  begin
    perform saving_transaction(false, 'Uji Liburan', 500000, v_wallet, null, null, current_date, v_save);
    v_ok := false;
  exception when raise_exception then v_ok := sqlerrm like 'SAVING_INSUFFICIENT:%';
  end;
  if not v_ok then raise exception 'FAIL: ambil melebihi saldo tabungan'; end if;

  -- Pos Belanja di tabungan: ditolak.
  begin
    perform saving_transaction(true, 'Uji Liburan', 1000, v_wallet, null, null, current_date, v_need);
    v_ok := false;
  exception when raise_exception then v_ok := true;
  end;
  if not v_ok then raise exception 'FAIL: pos Belanja diterima di tabungan'; end if;

  -- Belanja dari tabungan: savings berkurang dengan pos, transaksinya tanpa pos.
  perform spend_from_saving('Uji Liburan', v_food, 100000, current_date, 'tiket', v_save);
  if (select sum(amount) from savings where pos_id = v_save) <> 300000 then raise exception 'FAIL: belanja dari tabungan'; end if;
  if exists (select 1 from transactions where note like 'tiket%' and pos_id is not null) then raise exception 'FAIL: transaksi tabungan berpos'; end if;

  -- Sunting baris tabungan: kosongkan lalu isi pos lagi.
  perform edit_saving_item(v_saving, 600000, true, null, null, null);
  if (select pos_id from savings where id = v_saving) is not null then raise exception 'FAIL: edit_saving_item kosongkan'; end if;
  perform edit_saving_item(v_saving, 600000, true, null, null, v_save);
  if (select pos_id from savings where id = v_saving) is distinct from v_save then raise exception 'FAIL: edit_saving_item isi'; end if;

  -- Rutin meneruskan pos.
  insert into recurring_transactions (user_id, category_id, wallet_id, amount, note, frequency, start_date, next_run_date, pos_id)
  values (auth.uid(), v_food, v_wallet, 1000, 'uji rutin', 'Harian', current_date, current_date, v_need) returning id into v_rec;
  perform run_due_recurring(current_date);
  if not exists (select 1 from transactions where note like 'uji rutin%' and pos_id = v_need) then raise exception 'FAIL: rutin tanpa pos'; end if;

  -- Sifat pos yang sudah dipakai tidak bisa diubah.
  begin
    update pos set kind = 'save' where id = v_need;
    v_ok := false;
  exception when raise_exception then v_ok := true;
  end;
  if not v_ok then raise exception 'FAIL: sifat pos berubah'; end if;

  -- Hapus pos: data tetap, pos jadi null; rutin tetap jalan.
  delete from pos where id = v_need;
  if exists (select 1 from transactions where pos_id = v_need) or exists (select 1 from recurring_transactions where id = v_rec and pos_id is not null)
  then raise exception 'FAIL: hapus pos tidak mengosongkan'; end if;
  if not exists (select 1 from transactions where note like 'uji rutin%') then raise exception 'FAIL: transaksi hilang saat pos dihapus'; end if;
  perform run_due_recurring(current_date + 1);
  if (select count(*) from transactions where note like 'uji rutin%') <> 2 then raise exception 'FAIL: rutin berhenti setelah pos dihapus'; end if;
end $$;

reset role;
select 'SEMUA LULUS' as hasil;
rollback;
