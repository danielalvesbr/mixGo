# MixGo

MixGo é um protótipo Flutter da disciplina TI4 para um DJ deck com Controller
Beta, Controller Full e Copilot AI.

## Tecnologias

- Flutter e Dart
- Material Design e `CustomPainter`
- SQLite local para contas e biblioteca musical importada
- `audioplayers` para reprodução em dois decks independentes
- `file_picker` para importar áudio
- `flutter_midi_command` para comunicação MIDI
- `shared_preferences` para preferências e restauração local da sessão

## Estrutura

- `lib/main.dart`: ponto de entrada e rotas
- `lib/screens/`: telas e interface
- `lib/repositories/`: acesso a contas e biblioteca
- `lib/services/`: autenticação, áudio, MIDI, IA, recomendações e preferências
- `test/`: testes de navegação, persistência e integrações locais

## Telas e acesso

Splash, Controller Beta/Demo, Controller Full, Library, AI Login Required,
Assistant/Copilot, Login, Signup e Settings.

A Controller Beta representa o modo Demo/visitante. A Controller Full e o
Assistente exigem uma sessão local autenticada. Beta e Full usam a mesma
`ControllerSession`, criada sob demanda pelo `MyApp`, que mantém os decks e um
único `DeckAudioEngine` durante a navegação. Ao fechar a aplicação, `MyApp`
encerra a sessão e seus players; a reprodução não é restaurada após reiniciar.

## Planos demonstrativos

A rota `/plans` apresenta os planos Free e Premium e exige uma sessão local
autenticada. A escolha Premium é apenas uma simulação: fica salva localmente
por ID de conta em `SharedPreferences` e remove os banners demonstrativos da
Biblioteca e das Configurações. O plano Free mantém o acesso atual ao
Assistente, sem nova quota. O preço exibido é ilustrativo; não há cobrança,
rede de anúncios ou validação de assinatura. Recursos avançados de IA e
recomendações personalizadas são propostas futuras, não benefícios ativos.

## Biblioteca, áudio e recomendações

As faixas seed e seus metadados vêm de `assets/data/songs.json`; faixas
importadas e associações de áudio são registradas em SQLite. Áudios importados
são guardados em arquivos locais nas plataformas com armazenamento de arquivos
e como bytes no SQLite na Web. A biblioteca permite importar e remover faixas
importadas, editar metadados e associar áudio a faixas seed sem áudio.

Cada sessão da controladora possui dois players independentes, um por deck.
Play/Pause afeta a reprodução local; o jog busca na faixa e também envia MIDI. CUE, PFL, pads,
knobs, faders e crossfader enviam MIDI/atualizam a interface, mas não aplicam
por si só efeitos de mixagem ao áudio local. A entrada MIDI roteia PLAY e JOG
para o deck correspondente. A disponibilidade de formatos depende dos codecs
do sistema e do navegador.

As recomendações são distintas: a Beta usa `RecommendationService`, um score
local baseado em gênero, BPM, tonalidade e energia; o cartão da Full é
explicitamente um mock de interface; o Assistente usa Gemini com um contexto
JSON limitado da biblioteca. Spotify, pagamentos, backend e sincronização
entre dispositivos não estão implementados.

Contas e hashes de senha ficam no SQLite local. A sessão restaura somente o ID
do usuário pelas preferências locais; nenhuma senha é armazenada nelas.

## Assistente de IA

O assistente envia mensagens diretamente à API do Gemini pelo Flutter. Para
testes locais, configure a chave fora do código-fonte:

```bash
flutter run --dart-define=GEMINI_API_KEY=SUA_CHAVE
```

O valor fornecido por `--dart-define` ainda fica embutido no aplicativo
compilado e pode ser extraído. Não distribua uma chave privada em um cliente
Flutter/Web; uma integração de produção precisa de um serviço intermediário
que mantenha a credencial fora do aplicativo. É necessária conexão com a
internet.

## Validação

```bash
flutter analyze
flutter test
flutter build web --no-pub
```
