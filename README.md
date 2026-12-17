# MixGo — Controladora DJ virtual

O **MixGo** é uma aplicação multiplataforma desenvolvida em Flutter para explorar a experiência de mixagem DJ em um só lugar. Reúne duas versões de controladora, biblioteca musical local, reprodução em dois decks, integração MIDI e um assistente de IA.

O projeto é desenvolvido como parte do Trabalho Interdisciplinar do curso de Ciência da Computação da Pontifícia Universidade Católica de Minas Gerais (PUC Minas).

## Funcionalidades

### Controladoras Beta e Full

- **Beta:** modo de demonstração, acessível sem autenticação.
- **Full:** interface expandida, disponível após autenticação local.
- Dois decks independentes para selecionar e reproduzir faixas.
- Controles de Play/Pause, retomada e navegação pela faixa com jog wheels.
- **Volume master** ajustável durante a reprodução, aplicado aos dois decks e compartilhado entre as controladoras durante a sessão.
- Três tamanhos de texto — Pequeno, Médio e Grande — com cartões de faixa adaptáveis ao conteúdo.
- A Full também inclui controles visuais de canal, knobs, pads, PFL e crossfader.

Os controles MIDI enviam mensagens e atualizam a interface. Com exceção do volume master, os faders, knobs, pads, CUE/PFL e crossfader não aplicam efeitos de mixagem ao áudio local.

### Biblioteca musical

- Faixas iniciais e metadados carregados de `assets/data/songs.json`.
- Importação e remoção de faixas de áudio.
- Edição de metadados e associação de áudio a faixas sem arquivo.
- Armazenamento local das músicas importadas e reprodução nos decks.

O armazenamento de áudio depende da plataforma: são usados arquivos locais nas plataformas compatíveis e bytes no SQLite na Web. Formatos reproduzíveis também dependem dos codecs disponíveis no sistema ou navegador.

### MIDI

A aplicação usa `flutter_midi_command` para comunicação com dispositivos MIDI compatíveis. Os controles podem transmitir mensagens MIDI, e comandos de Play e jog recebidos podem ser encaminhados ao deck correspondente.

### Assistente de IA

O Assistente envia mensagens à API do Gemini e pode usar um contexto limitado da biblioteca musical. É necessário configurar uma chave de API para usar esse recurso.

### Conta, configurações e planos demonstrativos

- Contas e biblioteca são armazenadas localmente em SQLite.
- A sessão local restaura o ID do usuário; senhas não são armazenadas nas preferências.
- Preferências incluem tema, forma de onda e tamanho do texto.
- A rota `/plans` apresenta opções Free e Premium. A seleção Premium é apenas demonstrativa e fica salva localmente por conta.

## Arquitetura

A aplicação está organizada em módulos Flutter:

- `lib/screens/`: telas, controladoras, biblioteca e fluxos de conta.
- `lib/widgets/`: componentes reutilizáveis da interface.
- `lib/services/`: sessão das controladoras, áudio, MIDI, autenticação, IA, recomendações e configurações.
- `lib/repositories/`: acesso aos dados da biblioteca e das contas.
- `lib/models/`: modelos de dados.
- `test/`: testes de interface, serviços, persistência e integração.

Beta e Full compartilham a mesma `ControllerSession` durante a navegação. Ela mantém um `DeckAudioEngine` com dois players independentes. Ao encerrar o aplicativo, a sessão e os players são encerrados; a reprodução não é restaurada ao reiniciar.

## Tecnologias

- **Flutter e Dart** — aplicação e interface multiplataforma.
- **SQLite** — dados locais de contas e biblioteca.
- **audioplayers** — reprodução de áudio nos dois decks e controle de volume.
- **flutter_midi_command** — integração MIDI.
- **shared_preferences** — preferências e estado local de demonstração.
- **file_picker** — seleção de arquivos de áudio.
- **Gemini API** — integração do Assistente de IA.

## Limitações atuais

O MixGo é um protótipo acadêmico. No momento:

- O áudio é reproduzido localmente; os controles MIDI não aplicam efeitos de mixagem ao áudio.
- A recomendação da Beta usa um score local baseado em gênero, BPM, tonalidade e energia.
- O cartão de recomendação da Full é um mock visual.
- Os planos não processam pagamentos, e não há rede de anúncios ou validação de assinatura.
- Não há integração com Spotify, backend próprio ou sincronização entre dispositivos.
- A chave Gemini fornecida ao aplicativo cliente pode ser extraída do binário. Não distribua uma chave privada em uma versão pública; uma integração de produção deve manter a credencial em um serviço intermediário.

## Como executar

### Pré-requisitos

- [Flutter SDK](https://docs.flutter.dev/get-started/install) e Dart.
- Git.
- SDK e ferramentas da plataforma de destino, como Android SDK para Android.

### Clonar e instalar

```bash
git clone https://github.com/ICEI-PUC-Minas-CC-TI/plmg-cc-2026-2-ti4-plug-cc-2026-2-ti4-group-11.git
cd plmg-cc-2026-2-ti4-plug-cc-2026-2-ti4-group-11/Codigo
flutter pub get
```

Confira os dispositivos disponíveis e execute:

```bash
flutter devices
flutter run
```

Para selecionar um dispositivo específico:

```bash
flutter run -d <device_id>
```

### Configurar o Assistente

Para testes locais, forneça a chave sem incluí-la no código-fonte:

```bash
flutter run --dart-define=GEMINI_API_KEY=SUA_CHAVE
```

O valor de `--dart-define` fica embutido no aplicativo compilado. Essa configuração é adequada apenas para desenvolvimento e testes controlados.

## Testes e análise

```bash
flutter analyze
flutter test
```

## Estrutura do repositório

```text
.
├── Codigo/          # Aplicação Flutter, assets e testes
├── Documentacao/    # Requisitos e documentação técnica
├── Artefatos/       # Protótipos e materiais do projeto
└── Divulgacao/      # Apresentações e materiais de divulgação
```

## Equipe

### Alunos

- Daniel Alves Gonçalves
- Gabriel Pereira Couto Rodrigues 
- Guilherme Henrique Vieira 
- Gustavo Sales Santos 
- Larissa Varella Araújo 

### Professores responsáveis

- Cristiano Neves Rodrigues
- Ilo Amy Saldanha Riveiro
- Pedro Henrique Ramos Costa
- Rosilane Ribeiro da Mota

## Projeto acadêmico

**Instituição:** Pontifícia Universidade Católica de Minas Gerais (PUC Minas)  
**Curso:** Ciência da Computação  
**Projeto:** MixGo  
**Período:** 2026/2
