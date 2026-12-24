# AI Usage Hub — Widget KDE Plasma 6

Widget nativo para **KDE Plasma 6** que reúne em um só lugar o uso, limites de **5h** e **semanal (7 dias)**, contagem regressiva de reset, ritmo de consumo e modelos locais de todos os seus LLMs instalados:

- **Claude** (Claude Code OAuth — sessão 5h, semanal 7d, breakdown por modelo, refresh silencioso de token)
- **Codex / ChatGPT** (OpenAI Codex CLI — janela 5h, semanal 7d, cooldowns e créditos)
- **Gemini / Antigravity** (`agy usage` — cotas separadas de *Gemini Models* e *Claude & GPT Models* com chips dos modelos)
- **OpenCode** (estatísticas locais das últimas 5h e 7 dias: tokens, sessões, prompts e modelos usados)
- **Ollama** (status do servidor local, modelos ativos em VRAM/RAM e lista de modelos instalados em disco)
- **Cursor** (opcional — detecção de conta nas configurações)

## Recursos

- **100% nativo ao tema do KDE (`Kirigami.Theme`)**: adapta-se automaticamente a temas claro/escuro, cor de destaque do sistema e Panel Colorizer.
- **3 estilos no painel**: Anéis por provedor, Pílulas com ícone + `%`, ou Resumo compacto (ícone único + maior pressão).
- **Alternância rápida Usado / Livre** direto no cabeçalho do popup.
- **Marcador de ritmo (pacing)**: indica visualmente quanto tempo da janela (5h ou 7d) já passou versus quanto você consumiu.
- **Tendência de 7 dias**: histórico local salvo em `~/.cache/ia-widget/history.json`.
- **Notificações do KDE**: alerta quando algum provedor atinge o limiar configurado.

## Instalação

```bash
./install.sh
```

Depois, clique com o botão direito no seu painel do KDE Plasma → **Adicionar ou gerenciar widgets** → procure por **AI Usage Hub**.

## Desinstalação

```bash
./uninstall.sh
```
