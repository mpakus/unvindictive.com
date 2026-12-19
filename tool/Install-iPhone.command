#!/bin/zsh
# Local release install on a single paired iPhone. Never target a simulator.
set -euo pipefail
cd "${0:A:h:h}"
export PATH="/opt/homebrew/bin:$PATH"
printf '%s\n' 'Ищу подключённый iPhone…'
device="$(rtk proxy xcrun xcdevice list --timeout 6 | rtk proxy python3 -c '
import json, sys
phones=[d for d in json.load(sys.stdin) if not d.get("simulator", True)
        and d.get("available") and d.get("modelCode","").startswith("iPhone")
        and d.get("platform","").endswith("iphoneos")]
if len(phones)==1:
    print(phones[0]["identifier"])
elif phones:
    print("Подключено несколько iPhone. Оставьте подключённым только один.",file=sys.stderr)
else:
    print("Разблокируйте iPhone, подключите его к Mac и подтвердите доверие.",file=sys.stderr)
')"
[[ -n "$device" ]] || exit 1

if ! rtk proxy security find-identity -v -p codesigning | rtk proxy grep -E '"(Apple Development|iPhone Developer):' >/dev/null; then
  printf '%s\n' 'Нужна подпись iOS. В Xcode выберите Runner → Signing & Capabilities → Team, затем запустите приложение на iPhone один раз.'
  rtk proxy open ios/Runner.xcworkspace
  exit 2
fi
printf '%s\n' 'Собираю и запускаю Unvindictive на iPhone…'
rtk proxy flutter run --release --no-resident -d "$device"
