# MixGo - Controlador DJ Virtual com Biblioteca Musical e Assistente Inteligente

O **MixGo** é uma aplicação multiplataforma de mixagem musical que reúne um controlador DJ virtual, uma biblioteca musical e um assistente inteligente em uma única interface. O projeto busca oferecer uma experiência de mixagem acessível e adaptável a diferentes dispositivos, combinando recursos de reprodução, organização musical e interação.

O projeto é desenvolvido como parte do Trabalho Interdisciplinar do curso de Ciência da Computação da Pontifícia Universidade Católica de Minas Gerais (PUC Minas).

---

## Alunos integrantes da equipe

- Daniel Alves Gonçalves
- Gabriel Pereira Couto Rodrigues
- Guilherme Pereira Couto Rodrigues
- Guilherme Henrique Vieira
- Gustavo Sales Santos
- Joshua Victor Costa e Pereira
- Larissa Varella Araújo

## Professores responsáveis

- Cristiano Neves Rodrigues
- Ilo Amy Saldanha Riveiro
- Pedro Henrique Ramos Costa
- Rosilane Ribeiro da Mota

---

## Resumo

O MixGo é uma aplicação de mixagem musical desenvolvida para proporcionar uma experiência de controlador DJ virtual integrada a ferramentas de organização e assistência musical. A aplicação reúne controles de reprodução, decks independentes, jog wheels, biblioteca musical e uma área dedicada ao assistente inteligente.

Desenvolvido em Flutter e Dart, o projeto utiliza o Flame para a construção dos elementos interativos do controlador DJ e SQLite para persistência local de dados. A aplicação possui interfaces adaptadas a diferentes dimensões de tela, incluindo versões compacta e completa do controlador.

A arquitetura também contempla integração com dispositivos MIDI e funcionalidades de inteligência artificial, permitindo a evolução do sistema para oferecer recursos adicionais de controle, assistência e recomendação musical.

## Problema

Ferramentas de mixagem musical podem apresentar interfaces complexas para usuários iniciantes, dificultando o acesso aos recursos de controle e reprodução. Por outro lado, aplicações mais simples podem não oferecer recursos suficientes para organização musical, interação ou personalização da experiência.

Além disso, a utilização de controladores DJ em diferentes dispositivos exige interfaces adaptáveis, capazes de preservar a usabilidade dos controles e a organização dos elementos visuais.

Diante desse cenário, o projeto busca investigar como reunir recursos de mixagem, gerenciamento de músicas e assistência inteligente em uma única aplicação, reduzindo barreiras de utilização e proporcionando uma experiência integrada.

## Solução proposta

O MixGo propõe uma aplicação multiplataforma desenvolvida em Flutter, com funcionalidades organizadas em módulos que permitem ao usuário acessar diferentes recursos da experiência musical.

Entre os principais recursos da aplicação estão:

- **Controlador DJ virtual:** interface de mixagem com decks independentes e controles de reprodução.
- **Controlador compacto (Beta):** interface adaptada a uma experiência mais compacta.
- **Controlador completo (Full):** interface expandida com maior quantidade de controles e elementos de interação.
- **Biblioteca musical:** importação, organização, seleção e reprodução de músicas.
- **Reprodução de áudio:** controles de Play, Pause e retomada de reprodução.
- **Jog wheels:** interação com a posição da reprodução, permitindo manipulação do áudio por meio dos controles virtuais.
- **Integração MIDI:** estrutura de comunicação com dispositivos e controladores MIDI compatíveis.
- **Assistente inteligente:** área dedicada a funcionalidades de assistência e interação com inteligência artificial.
- **Autenticação e configurações:** gerenciamento de conta e preferências da aplicação.

A aplicação foi desenvolvida com uma estrutura modular, permitindo que funcionalidades sejam evoluídas e integradas de forma independente.

## Arquitetura da solução

O MixGo é estruturado em módulos de interface, componentes interativos, gerenciamento de dados e serviços, organizados para facilitar a manutenção e evolução da aplicação.

### Interface e navegação

A camada de apresentação reúne as principais telas e fluxos da aplicação:

- Splash Screen;
- Login;
- Cadastro;
- Biblioteca musical;
- Controlador DJ Beta;
- Controlador DJ Full;
- Assistente inteligente;
- Configurações.

A navegação entre as interfaces é realizada por meio do sistema de rotas do Flutter.

### Controlador DJ

O controlador virtual utiliza o Flame para estruturar os elementos gráficos e interativos relacionados à mixagem musical.

A aplicação disponibiliza duas versões do controlador:

- **Beta:** interface compacta, voltada a uma experiência simplificada de controle.
- **Full:** interface expandida, com maior espaço para os elementos de mixagem e interação.

Os controladores possuem decks independentes, permitindo selecionar músicas e controlar sua reprodução. Os elementos de interação, como jog wheels e controles de reprodução, são conectados ao gerenciamento de áudio da aplicação.

### Biblioteca musical

A biblioteca musical permite importar arquivos de áudio, armazenar informações sobre as músicas e disponibilizá-las para seleção nos decks do controlador.

Os dados da biblioteca são armazenados localmente utilizando SQLite, permitindo preservar as informações das músicas importadas entre sessões da aplicação.

### Reprodução e gerenciamento de áudio

O gerenciamento de áudio é responsável pela reprodução das músicas selecionadas, pelo controle de cada deck e pela interação entre os componentes do controlador e os mecanismos de reprodução.

A estrutura permite que os decks operem de forma independente, oferecendo controles de reprodução e interação com a posição do áudio.

### Integração MIDI

O projeto contempla uma estrutura de integração MIDI para permitir a comunicação entre os controles da aplicação e dispositivos externos compatíveis.

Essa integração possibilita a evolução do MixGo para utilização com controladores físicos, associando comandos MIDI às ações correspondentes nos decks e controles virtuais.

### Assistente inteligente

A aplicação possui uma área dedicada ao assistente inteligente, projetada para incorporar recursos de assistência musical, interação por linguagem natural e recomendações.

O módulo permite a evolução de funcionalidades voltadas à seleção de músicas e à criação de combinações musicais, considerando características como estilo, ritmo e energia.

### Persistência de dados

A persistência local utiliza SQLite para armazenar dados necessários à aplicação, incluindo informações de usuários e músicas importadas.

A arquitetura de armazenamento foi organizada para atender às diferentes plataformas suportadas, mantendo os dados locais e permitindo futuras integrações com serviços externos.

### Integrações e evoluções futuras

A arquitetura permite a evolução do projeto para incorporar:

- Armazenamento e sincronização em nuvem;
- Integração com serviços externos de autenticação;
- Ampliação da compatibilidade com controladores MIDI;
- Recursos adicionais de inteligência artificial;
- Sistemas de recomendação musical;
- Novas funcionalidades de mixagem e processamento de áudio.

---

## 🛠️ Tecnologias utilizadas

| Tecnologia | Utilização |
|---|---|
| **Dart** | Linguagem principal do projeto |
| **Flutter** | Framework para desenvolvimento multiplataforma |
| **Flame** | Componentes gráficos e interativos do controlador DJ |
| **SQLite** | Persistência local de dados |
| **MIDI** | Comunicação e integração com controladores MIDI |
| **Git** | Controle de versão |
| **GitHub** | Hospedagem do repositório e colaboração |
| **Figma** | Prototipação e design de interfaces |
| **Visual Studio Code** | Ambiente de desenvolvimento |
| **Android Studio** | Ferramentas de desenvolvimento e suporte ao Android |

---

## Instruções de utilização

### Pré-requisitos

Para executar o projeto localmente, é necessário possuir:

- [Flutter SDK](https://docs.flutter.dev/get-started/install);
- Dart SDK (incluído no Flutter);
- Git;
- Android SDK, caso a execução seja realizada em dispositivos Android ou emuladores;
- Ferramentas de desenvolvimento específicas da plataforma de destino.

### Clonagem do repositório

Clone o repositório:

```bash
git clone https://github.com/ICEI-PUC-Minas-CC-TI/plmg-cc-2026-2-ti4-plug-cc-2026-2-ti4-group-11.git
```

Acesse o diretório do projeto:

```bash
cd plmg-cc-2026-2-ti4-plug-cc-2026-2-ti4-group-11
```

### Instalação das dependências

Acesse o diretório da aplicação:

```bash
cd Codigo
```

Instale as dependências:

```bash
flutter pub get
```

### Verificação dos dispositivos disponíveis

Para verificar os dispositivos e plataformas disponíveis para execução:

```bash
flutter devices
```

### Execução da aplicação

Execute o projeto em um dispositivo ou plataforma compatível:

```bash
flutter run
```

Caso existam múltiplos dispositivos disponíveis, selecione o dispositivo desejado:

```bash
flutter run -d <device_id>
```

### Testes automatizados

Para executar os testes automatizados do projeto:

```bash
flutter test
```

### Análise estática

Para verificar possíveis problemas no código:

```bash
flutter analyze
```

---

## Estrutura do repositório

```text
.
├── Codigo/
│   └── Código-fonte da aplicação Flutter
│       ├── lib/
│       ├── test/
│       ├── android/
│       ├── windows/
│       ├── web/
│       └── ...
├── Documentacao/
│   └── Relatórios, requisitos e documentação técnica
├── Artefatos/
│   └── Diagramas, protótipos e especificações
└── Divulgacao/
    └── Apresentações, vídeos e materiais de divulgação
```

### Diretórios

| Diretório | Descrição |
|---|---|
| **`Codigo/`** | Código-fonte da aplicação, componentes, módulos, testes e arquivos de configuração. |
| **`Documentacao/`** | Relatórios, requisitos, documentação técnica, arquitetura e documentos relacionados ao desenvolvimento. |
| **`Artefatos/`** | Diagramas, protótipos, especificações, atas e outros artefatos produzidos durante o projeto. |
| **`Divulgacao/`** | Apresentações, vídeos, imagens e materiais utilizados para divulgação do projeto. |

---

## Projeto acadêmico

Projeto desenvolvido no âmbito do Trabalho Interdisciplinar do curso de Ciência da Computação da **Pontifícia Universidade Católica de Minas Gerais (PUC Minas)**.

**Instituição:** PUC Minas  
**Curso:** Ciência da Computação  
**Projeto:** MixGo  
**Período:** 2026/2
