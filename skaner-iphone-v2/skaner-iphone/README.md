# Skaner kodów: iPhone -> komputer (Wi-Fi)

## Budowanie
1. Utwórz repozytorium na github.com.
2. Rozpakuj ZIP i wgraj całą zawartość, razem z ukrytym folderem `.github`
   (najłatwiej przez GitHub Desktop).
3. Zakładka Actions -> Build -> poczekaj na zielony znaczek.
4. Na dole strony przebiegu pobierz `Skaner-ipa` i `odbiornik-windows`.

## Instalacja na iPhonie
IPA jest niepodpisane. Zainstaluj je przez Sideloadly lub AltStore ze swoim Apple ID.
Z darmowym kontem aplikacja działa 7 dni, potem trzeba ją podpisać ponownie.
Włącz na telefonie Tryb dewelopera (Ustawienia -> Prywatność i ochrona).

## Używanie
1. Na PC uruchom `odbiornik.exe` i zezwól na dostęp w sieci prywatnej (zapora).
2. Telefon i PC w tej samej sieci Wi-Fi.
3. W aplikacji wpisz IP i PIN z okna odbiornika, zezwól na kamerę i sieć lokalną.
4. Kliknij pole na kod w POS i skanuj.

Jeśli POS działa jako administrator, odbiornik też uruchom jako administrator.
Kody są przesyłane bez szyfrowania: używaj tylko w zaufanej sieci.
