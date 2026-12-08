-- Uji migrasi 202612040002_budget_periods di Supabase sungguhan, tanpa jejak
-- (ROLLBACK di akhir). Gagal = error "FAIL: ...". Lulus = "SEMUA LULUS".
-- Uji kering sebelum migrasi: tempel isi migrasi di tempat penanda.

begin;

-- <<MIGRATION>>

insert into auth.users (id, aud, role, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'authenticated', 'authenticated', 'period-test-a@example.invalid'),
  ('00000000-0000-4000-8000-0000000000b2', 'authenticated', 'authenticated', 'period-test-b@example.invalid');

create temp table t (k text primary key, v bigint) on commit drop;
grant all on t to authenticated;

do $$ begin
  if has_function_privilege('anon', 'public.save_budget_period(bigint,date,date,jsonb)', 'execute')
  then raise exception 'FAIL: anon bisa memanggil save_budget_period'; end if;
  if has_function_privilege('anon', 'public.set_budget(bigint,bigint,bigint,numeric)', 'execute')
  then raise exception 'FAIL: anon bisa memanggil set_budget'; end if;
end $$;

set local role authenticated;

-- User B: satu periode dan satu pos, dicatat untuk diserang user A.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000b2","role":"authenticated"}', true);
insert into t values ('period_b', save_budget_period(null, '2027-01-01', '2027-01-31', '[]'));
insert into t select 'pos_b', id from pos where name = 'Kebutuhan';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);

do $$
declare
  v_need bigint := (select id from pos where name = 'Kebutuhan');
  v_want bigint := (select id from pos where name = 'Keinginan');
  v_save bigint := (select id from pos where name = 'Tabungan');
  v_food bigint;
  v_salary bigint;
  v_p1 bigint;
  v_p2 bigint;
  v_msg text;
begin
  insert into categories (user_id, name, is_expense) values (auth.uid(), 'Uji Makan', true) returning id into v_food;
  insert into categories (user_id, name, is_expense) values (auth.uid(), 'Uji Gaji', false) returning id into v_salary;

  -- Buat periode dengan anggaran pos dan batas kategori.
  v_p1 := save_budget_period(null, '2026-11-25', '2026-12-24', jsonb_build_array(
    jsonb_build_object('pos_id', v_need, 'amount', 2000000),
    jsonb_build_object('pos_id', v_want, 'amount', 1000000),
    jsonb_build_object('pos_id', v_need, 'category_id', v_food, 'amount', 900000),
    jsonb_build_object('pos_id', v_save, 'amount', 0)));
  if (select count(*) from budgets where period_id = v_p1) <> 3 then raise exception 'FAIL: anggaran periode baru (nominal 0 dilewati)'; end if;
  if (select user_id from budget_periods where id = v_p1) <> auth.uid() then raise exception 'FAIL: pemilik periode'; end if;

  -- Tumpang tindih tepat di end_date ditolak; bersebelahan boleh.
  begin
    perform save_budget_period(null, '2026-12-24', '2027-01-23', '[]');
    raise exception 'FAIL: tumpang tindih di tanggal akhir lolos';
  exception when others then
    if sqlerrm not like 'Periode bertabrakan dengan 25 Nov 2026 – 24 Des 2026.' then raise exception 'FAIL: pesan tabrakan: %', sqlerrm; end if;
  end;
  v_p2 := save_budget_period(null, '2026-12-25', '2027-01-24', '[]');

  -- Periode user B (Januari 2027) tidak membuat periode A bertabrakan.
  if exists (select 1 from budget_periods where id = (select v from t where k = 'period_b')) then raise exception 'FAIL: periode B terlihat'; end if;

  -- Ubah periode ke rentang yang menabrak periode lain ditolak.
  begin
    perform save_budget_period(v_p2, '2026-12-01', '2027-01-24', '[]');
    raise exception 'FAIL: ubah ke rentang bertabrakan lolos';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
  begin
    perform save_budget_period(null, '2027-03-10', '2027-03-01', '[]');
    raise exception 'FAIL: tanggal terbalik lolos';
  exception when others then
    if sqlerrm not like 'Tanggal selesai%' then raise exception 'FAIL: pesan tanggal terbalik: %', sqlerrm; end if;
  end;

  -- Ubah periode mengganti seluruh anggaran.
  perform save_budget_period(v_p1, '2026-11-25', '2026-12-24', jsonb_build_array(jsonb_build_object('pos_id', v_need, 'amount', 2500000)));
  if (select count(*) from budgets where period_id = v_p1) <> 1
     or (select amount from budgets where period_id = v_p1) <> 2500000 then raise exception 'FAIL: ubah periode mengganti anggaran'; end if;

  -- set_budget upsert dan hapus.
  perform set_budget(v_p1, v_need, v_food, 500000);
  perform set_budget(v_p1, v_need, v_food, 600000);
  if (select amount from budgets where period_id = v_p1 and category_id = v_food) <> 600000
     or (select count(*) from budgets where period_id = v_p1) <> 2 then raise exception 'FAIL: set_budget upsert'; end if;
  perform set_budget(v_p1, v_need, v_food, 0);
  if exists (select 1 from budgets where period_id = v_p1 and category_id = v_food) then raise exception 'FAIL: set_budget hapus'; end if;
  perform set_budget(v_p1, v_save, null, 1000000);

  -- Aturan isi anggaran.
  begin
    perform set_budget(v_p1, v_need, v_salary, 100000);
    raise exception 'FAIL: batas kategori pemasukan lolos';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if;
  end;
  begin
    perform set_budget(v_p1, v_save, v_food, 100000);
    raise exception 'FAIL: batas kategori di pos Menabung lolos';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if;
  end;
  begin
    perform set_budget(v_p1, (select v from t where k = 'pos_b'), null, 100000);
    raise exception 'FAIL: pos user B dipakai';
  exception when others then
    if sqlerrm <> 'Pos tidak ditemukan.' then raise exception 'FAIL: pesan pos asing: %', sqlerrm; end if;
  end;
  begin
    perform set_budget((select v from t where k = 'period_b'), v_need, null, 100000);
    raise exception 'FAIL: periode user B dipakai';
  exception when others then
    if sqlerrm <> 'Periode tidak ditemukan.' then raise exception 'FAIL: pesan periode asing: %', sqlerrm; end if;
  end;

  -- Hapus pos menghapus anggarannya; hapus periode menghapus anggarannya.
  delete from pos where id = v_save;
  if exists (select 1 from budgets where pos_id = v_save) then raise exception 'FAIL: anggaran pos terhapus masih ada'; end if;
  perform set_budget(v_p2, v_want, null, 100000);
  delete from budget_periods where id = v_p2;
  if exists (select 1 from budgets where period_id = v_p2) then raise exception 'FAIL: anggaran periode terhapus masih ada'; end if;
end $$;

-- User B tetap utuh.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000b2","role":"authenticated"}', true);
do $$ begin
  if (select count(*) from budget_periods) <> 1 then raise exception 'FAIL: periode B berubah'; end if;
end $$;

reset role;
select 'SEMUA LULUS' as hasil;
rollback;
