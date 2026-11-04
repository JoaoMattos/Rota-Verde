# Regras do R8 (o encolhedor de código) para o build de release.
#
# O Flutter e cada plugin já trazem as regras de que precisam (os "consumer
# rules" entram sozinhos). Este arquivo só existe para o que o aplicativo
# precisar de seu e para ter onde escrever a regra quando um plugin novo
# quebrar só no release.
#
# SINAL de que falta uma regra aqui: o app funciona com `flutter run` (debug) e
# fecha ao abrir, ou uma função de um plugin falha, só no pacote de release.
# Veja o erro com `adb logcat | findstr /i "ClassNotFound NoSuchMethod"` e
# acrescente `-keep class <a classe que sumiu> { *; }`.
