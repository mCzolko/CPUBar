# CPUBar

Aplikace do horní lišty macOS, která ukazuje vytížení a teplotu procesoru na Apple Silicon.

- V liště: vytížení CPU a průměrná teplota čipu (lze přepnout na jen jedno z nich).
- Po kliknutí: graf vytížení a teploty za poslední 3 minuty, vytížení jednotlivých jader podle typu (Super / Výkonná / Úsporná) a další teploty (nejteplejší místo čipu, SSD, baterie a senzory `TVA0` a `TAOL` z SMC).
- Volitelné spouštění po přihlášení.

Teploty se čtou přes neveřejné rozhraní `IOHIDEventSystem` a ze SMC, bez administrátorských práv. Senzory `TVA0` a `TAOL` Apple nedokumentuje; `TVA0` se zdá odpovídat teplotě okolí.

## Sestavení

Potřebuje Xcode (Swift 6) a macOS 14 nebo novější.

```sh
./build.sh           # sestaví build/CPUBar.app
./build.sh install   # navíc nainstaluje do ~/Applications a spustí
```
