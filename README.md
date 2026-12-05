# NewGame — Isekai: Rebirth

Protótipo de um RPG de fantasia medieval em 3D, feito em **Rust** para priorizar desempenho e chegar a celulares Android.

## Tecnologia
- Rust
- [Macroquad](https://macroquad.rs/): framework leve para jogos 2D/3D.
- Renderização 3D simples, adequada para começar em aparelhos móveis.

## Protótipo atual
- Cena 3D com terreno, árvores, torre e iluminação.
- Personagem controlável.
- Controles por teclado e joystick virtual/touch.
- Slime de treinamento.
- Baú com sorteio ponderado de itens em sete raridades.

## Executar no computador
Instale Rust e execute:
```sh
cargo run --release
```

## Android
O projeto está sendo preparado para build Android. O APK ainda não está incluído neste repositório. Consulte a documentação do Macroquad para configurar o SDK/NDK e gerar o pacote Android.

## Próximas etapas
1. Validar o protótipo no Android.
2. Adicionar combate, vida e IA simples para monstros.
3. Criar inventário e equipamentos.
4. Expandir o mapa e as masmorras.

Este é um protótipo em desenvolvimento, não uma versão final.
