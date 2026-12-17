# 02 - Escopo e Requisitos

## Escopo da solucao

Aplicacao multiplataforma (Android, Windows, Linux e Web) desenvolvida em **Flutter/Dart** que integra em uma unica interface:
- **Controlador DJ Virtual** com dois decks independentes (`Beta` compacto e `Full` completo), jog wheels interativos, controles de Play/Pause/Cue, faders, knobs de equalizacao e crossfader.
- **Biblioteca Musical Local** com catalogo embarcado (`songs.json`), busca por titulo/artista/genero e importacao de arquivos de audio locais (`.mp3`, `.wav`, `.m4a`, `.aac`, `.ogg`) persistidos em **SQLite**.
- **Sistema de Autenticacao e Configuracoes** com cadastro, login, edicao de perfil, exclusao de conta (hash `BCrypt` em SQLite) e preferencias persistidas via `SharedPreferences` (tema claro/escuro/sistema, escala de fonte e exibicao de waveform/recomendacoes).
- **Assistente Inteligente e Recomendacao Musical** com chat conversacional integrado a API **Google Gemini** e motor de recomendacao por compatibilidade de genero, BPM, tonalidade (escala Camelot) e energia.
- **Integracao MIDI** com mapeamento de notas e Control Changes (CC) para envio e recepcao de comandos entre o controlador virtual e dispositivos/softwares MIDI.

---

## Requisitos funcionais

| ID | Requisito | Prioridade | Observacoes |
| --- | --- | --- | --- |
| RF-001 | **Autenticacao e Gestao de Conta:** Permitir cadastro, login, logout, edicao de nome/e-mail, alteracao de senha e exclusao de conta com armazenamento local seguro. | Alta | Implementado em `UserRepository` e `AuthService` com SQLite e hash `BCrypt`. |
| RF-002 | **Controlador DJ Virtual Dual-Deck:** Disponibilizar dois decks independentes (Deck A e Deck B) com reproducao simultanea, Play/Pause, Cue, Jog Wheel para busca/ajuste fino de posicao e modos de interface compacto (`Beta`) e expandido (`Full`). | Alta | Implementado em `ControllerBetaScreen`, `ControllerFullScreen` e `DeckAudioEngine` (`audioplayers`). |
| RF-003 | **Biblioteca Musical e Importacao Local:** Listar faixas do catalogo, filtrar por titulo, artista ou genero, importar arquivos de audio do dispositivo e carrega-los nos decks. | Alta | Implementado em `LibraryScreen`, `SongRepository` e `SQLHelper` (tabela `musicas_importadas`). |
| RF-004 | **Recomendacao de Faixas Compativeis:** Sugerir proximas musicas com base na faixa ativa, calculando compatibilidade por genero, proximidade de BPM, tonalidade harmonica e nivel de energia. | Media | Implementado em `RecommendationService` com pontuacao ponderada e regra harmonica Camelot. |
| RF-005 | **Assistente Musical Inteligente (Chat IA):** Disponibilizar interface conversacional para duvidas de mixagem e curadoria musical, mantendo o historico da sessao e exigindo usuario autenticado no fluxo de acesso restrito. | Media | Implementado em `AssistantScreen`, `AiChatService` (API Gemini) e `AiLoginRequiredScreen`. |
| RF-006 | **Comunicacao MIDI:** Mapear controles dos decks e mixer para envio de mensagens MIDI (`Note On/Off` e `CC`) e recepcao de comandos externos de Play e Jog Wheel. | Media | Implementado em `MidiService`, `MidiMap` e `DeckMidiInputRouter` (`flutter_midi_command`). |
| RF-007 | **Personalizacao e Configuracoes:** Permitir alternar tema (sistema, claro, escuro), tamanho do texto (pequeno, medio, grande) e exibicao de forma de onda/recomendacoes. | Baixa | Implementado em `SettingsScreen`, `SettingsFullScreen` e `AppSettings` (`SharedPreferencesAsync`). |

---

## Requisitos nao funcionais

| ID | Requisito | Prioridade | Observacoes |
| --- | --- | --- | --- |
| RNF-001 | **Multiplataforma e Responsividade:** Adaptar a interface para orientacao paisagem e diferentes resolucoes de tela por meio das visoes `Beta` e `Full`. | Alta | Configurado em `main.dart` (`landscapeLeft`/`landscapeRight`) e layouts flexiveis. |
| RNF-002 | **Persistencia Local Offline-First:** Garantir funcionamento da autenticacao, biblioteca musical e preferencias sem dependencia de servidor backend proprio. | Alta | Uso de `sqflite` / `sqflite_common_ffi` / `sqflite_common_ffi_web` e `SharedPreferencesAsync`. |
| RNF-003 | **Seguranca de Credenciais:** Armazenar senhas exclusivamente em formato hash criptografico (`BCrypt`, fator de custo 12) executado fora da thread principal de UI (`Isolate`). | Alta | Implementado em `BcryptPasswordHasher` (`user_repository.dart`). |
| RNF-004 | **Concorrencia e Estabilidade de Audio:** Serializar operacoes assincronas por deck (`load`, `play`, `pause`, `jog`) para evitar condicoes de corrida durante a mixagem. | Alta | Fila sequencial `_enqueue` por deck em `DeckAudioEngine`. |
| RNF-005 | **Resiliencia na Comunicacao com IA:** Tratar timeouts, indisponibilidade de rede e erros transitorios (`HTTP 429/503`) com retentativas automaticas e modelo de fallback. | Media | Implementado em `GeminiAiChatProvider` com timeout de 45s e fallback de modelo. |
| RNF-006 | **Acessibilidade Visual:** Suportar ajuste dinamico de escala tipografica em toda a arvore de widgets e contraste adequado nos temas claro e escuro. | Media | Implementado via `_MixGoTextScaler` e `MixGoPalette`. |

---

## Restricoes

- O Assistente de IA (`AssistantScreen`) depende de conexao com a internet e chave valida da API Google Gemini (`AiChatConfiguration`).
- O banco SQLite local nao sincroniza dados entre plataformas distintas (ex.: Web vs. Desktop/Android).
- Formatos de audio suportados na importacao estao restritos a `.aac`, `.m4a`, `.mp3`, `.ogg` e `.wav`.
- A recepcao de entrada MIDI fisica suporta atualmente os comandos de `Play` e `Jog` nos canais 1 e 2.

---

## Criterios de sucesso

- Usuario consegue cadastrar-se, autenticar-se e manter dados persistidos apos reiniciar a aplicacao.
- Usuario consegue importar um arquivo de audio local, carrega-lo nos Decks A e B e reproduzir/ajustar ambas as faixas simultaneamente sem travamentos.
- Sistema apresenta recomendacoes ordenadas por compatibilidade musical (BPM, tom e genero) e responde a perguntas no Assistente de IA.
- Interface responde corretamente as alteracoes de tema, tamanho de texto e navegacao entre os modos `Beta` e `Full`.