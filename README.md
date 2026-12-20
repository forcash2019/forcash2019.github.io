# AXS Signal

Локальная страница для чтения заряда совместимых SRAM AXS компонентов через стандартную BLE-службу Battery Service и счётчика переключений из SRAM usage-таблицы.

Опубликованный сайт: https://forcash2019.github.io/

## Ограничения

- Требуется браузер с Web Bluetooth API, например актуальный Chrome или Edge на компьютере или Android.
- Компонент должен быть разбужен и предоставлять стандартную BLE-службу Battery Service (`0x180F`) с уровнем батареи (`0x2A19`).
- Счётчик читается из SRAM GATT-службы `d9050001` / характеристики `d9050003`; обычно для этого нужно подключиться к заднему переключателю, который передаёт таблицу компонентов.
- Показания BLE обрабатываются в браузере. Сводка скана отправляется в публичную историю Supabase только если пользователь дал согласие; форма обратной связи передаёт введённый текст в Formspree.
- Необязательная форма обратной связи отправляет только текст обращения в Formspree; аккаунт или email отправителю не нужны. Не отправляйте через неё персональные или конфиденциальные данные.
- Supabase stores one public current row per masked component ID. Rescanning the same ID updates its battery percentage, Actuation Count, and timestamp instead of adding another row. The site submits a masked serial (last five digits replaced with `*****`) only after the visitor checks the sharing-consent box. The visible serial prefix may still identify a component; distinct serials with the same visible prefix will share a row.

## Supabase setup

1. In the Supabase dashboard, open **SQL Editor**, paste the contents of [`supabase.sql`](supabase.sql), and run it. The migration upgrades older four-digit masks, removes duplicate masked IDs while keeping their newest readings, and enables row-level security. It is safe to rerun after schema changes.
2. The browser uses the project's public URL and publishable key in `index.html`. A publishable key is expected to be visible in a public website; never put a `service_role` or secret key in the site.
3. Use **Table Editor → `axs_scan_history`** in the Supabase dashboard to review the latest reading per masked component. The right-hand site panel lists components newest-updated first and paginates if there are more than 50.

Anonymous users can read the public table and call the validated upsert function, but cannot directly update or delete rows. The public function can still be abused to submit fake readings; there is no per-visitor rate limiting.

The site footer shows total page visits. It increments once per page load through a Supabase RPC and does not store visitor IDs. Run `supabase.sql` to create the counter table and function. Since the counter endpoint is public, automated reloads or direct requests can inflate it.
# AXS Signal
