import type { AssistantMessage } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import type { Component } from "@earendil-works/pi-tui";
import { stripTerminalSequences, Text, truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";

const formatTokens = (value: number): string => {
  if (value < 1_000) return String(value);
  if (value < 10_000) return `${(value / 1_000).toFixed(1)}k`;
  if (value < 1_000_000) return `${Math.round(value / 1_000)}k`;
  return `${(value / 1_000_000).toFixed(1)}M`;
};

function pair(left: string, right: string, width: number, rightMaxWidth = width): string {
  if (!right) return truncateToWidth(left, width);
  const fittedRight = truncateToWidth(right, Math.min(width, rightMaxWidth));
  const leftWidth = Math.max(0, width - visibleWidth(fittedRight) - 1);
  if (!leftWidth) return fittedRight;
  const fittedLeft = truncateToWidth(left, leftWidth);
  const gap = Math.max(1, width - visibleWidth(fittedLeft) - visibleWidth(fittedRight));
  return `${fittedLeft}${" ".repeat(gap)}${fittedRight}`;
}

// pi-usage is configured to emit labeled Codex windows; leave unknown formats untouched.
function codexQuota(status: string, theme: ExtensionContext["ui"]["theme"]): string | undefined {
  if (!status.startsWith("codex ")) return undefined;
  const windows = [...status.matchAll(/\b(5h|wk|7d):(\d{1,3})%(?: ↻([^\s·]+))?/g)];
  if (!windows.length) return undefined;

  const parts = windows.map(([, label, value, reset]) => {
    const used = Math.min(100, Math.max(0, Number(value)));
    const color = used >= 90 ? "error" : used >= 70 ? "warning" : "success";
    const filled = Math.round(used / 20);
    const bar = theme.fg(color, "━".repeat(filled)) + theme.fg("dim", "─".repeat(5 - filled));
    return `${theme.fg("dim", label === "wk" ? "7d" : label)} ${bar} ${theme.fg(color, `${used}%`)}${reset ? ` ${theme.fg("dim", `↻${reset}`)}` : ""}`;
  });
  return `${theme.fg("accent", "Codex")}  ${parts.join(theme.fg("dim", "  ·  "))}`;
}

const RUN_SUMMARY = "arnative-run-summary";
const exactTokens = new Intl.NumberFormat("en-US");

function elapsedText(ms: number): string {
  const seconds = Math.floor(ms / 1_000);
  if (seconds < 60) return `${(ms / 1_000).toFixed(1)}s`;
  const minutes = Math.floor(seconds / 60);
  const rest = `${minutes % 60}m ${seconds % 60}s`;
  return minutes < 60 ? rest : `${Math.floor(minutes / 60)}h ${rest}`;
}

function reportedTokens(total: unknown): number {
  return typeof total === "number" && Number.isFinite(total) && total > 0 ? total : 0;
}

class TimedToolResult implements Component {
  constructor(readonly inner: Component, private readonly timing: (text: string) => string, private readonly durationMs?: number) {}

  render(width: number): readonly string[] {
    const lines = this.inner.render(width);
    const last = lines.at(-1);
    const timer = last && stripTerminalSequences(last).trim();
    if (timer && /^Took (?:\d+h )?(?:\d+m )?\d+(?:\.\d+)?s$/.test(timer)) {
      return [...lines.slice(0, -1), truncateToWidth(this.timing(timer), width)];
    }
    if (this.durationMs === undefined) return lines;
    return [...lines, truncateToWidth(this.timing(`Took ${elapsedText(this.durationMs)}`), width)];
  }

  invalidate() { this.inner.invalidate(); }
  handleInput(data: string) { this.inner.handleInput?.(data); }
  handleMouse(event: Parameters<NonNullable<Component["handleMouse"]>>[0]) { return this.inner.handleMouse?.(event); }
}

export default function (pi: ExtensionAPI) {
  let run: { started: number; total: number } | undefined;
  const toolTokens = new Map<string, number>();

  const restoreToolTokens = (_event: unknown, ctx: ExtensionContext) => {
    toolTokens.clear();
    for (const entry of ctx.sessionManager.getBranch()) {
      if (entry.type !== "message" || entry.message.role !== "toolResult") continue;
      const total = reportedTokens(entry.message.usage?.totalTokens);
      if (total) toolTokens.set(entry.message.toolCallId, total);
    }
  };
  pi.on("session_start", restoreToolTokens);
  pi.on("session_tree", restoreToolTokens);
  pi.on("tool_execution_end", (event) => {
    if (event.parentToolCallId) return;
    const total = reportedTokens(event.result?.usage?.totalTokens);
    if (total) toolTokens.set(event.toolCallId, total);
  });

  pi.registerToolRenderer((_name, next) => {
    const original = next();
    const renderResult = original?.renderResult;
    if (!renderResult) return original;
    return {
      ...original,
      renderResult(result, options, theme, context) {
        const previous = context.lastComponent;
        const inner = renderResult(result, options, theme, {
          ...context,
          lastComponent: previous instanceof TimedToolResult ? previous.inner : previous,
        });
        const total = options.isPartial ? 0 : toolTokens.get(context.toolCallId);
        return total
          ? new TimedToolResult(inner, (text) => theme.fg("muted", `${text} · ${exactTokens.format(total)} tokens`), context.durationMs)
          : inner;
      },
    };
  });

  pi.registerEntryRenderer<{ durationMs: number; total: number }>(RUN_SUMMARY, (entry, _options, theme) => {
    if (!entry.data) return undefined;
    const { durationMs, total } = entry.data;
    const tokens = total ? ` · ${exactTokens.format(total)} tokens` : "";
    return new Text(theme.fg("muted", `Took ${elapsedText(durationMs)}${tokens}`), 1, 0);
  });

  pi.on("agent_start", (_event, ctx) => {
    if (ctx.mode === "tui") run ??= { started: performance.now(), total: 0 };
  });

  pi.on("message_end", (event) => {
    const message = event.message;
    if (message.role !== "assistant" && message.role !== "toolResult") return;
    const total = reportedTokens(message.usage?.totalTokens);
    if (message.role === "toolResult" && total) toolTokens.set(message.toolCallId, total);
    if (run) run.total += total;
  });

  pi.on("agent_settled", () => {
    if (!run) return;
    // Custom entries show in the transcript without adding to the model prompt.
    pi.appendEntry(RUN_SUMMARY, { durationMs: performance.now() - run.started, total: run.total });
    run = undefined;
  });
  pi.on("session_shutdown", () => { run = undefined; });

  const install = (ctx: ExtensionContext) => {
    if (!ctx.hasUI) return;

    ctx.ui.setFooter((tui, theme, footerData) => {
      const unsubscribe = footerData.onBranchChange(() => tui.requestRender());

      return {
        dispose: unsubscribe,
        invalidate() {},
        render(width: number): string[] {
          let input = 0;
          let output = 0;
          let cost = 0;

          for (const entry of ctx.sessionManager.getBranch()) {
            if (entry.type !== "message" || entry.message.role !== "assistant") continue;
            const message = entry.message as AssistantMessage;
            input += message.usage.input;
            output += message.usage.output;
            cost += message.usage.cost.total;
          }

          const model = ctx.model;
          const modelLabel = model?.name || model?.id || "No model";
          const thinking = ctx.thinkingLevel && ctx.thinkingLevel !== "off"
            ? ` · ${ctx.thinkingLevel}`
            : "";
          const home = process.env.HOME;
          const cwd = home && (ctx.cwd === home || ctx.cwd.startsWith(`${home}/`))
            ? `~${ctx.cwd.slice(home.length)}`
            : ctx.cwd;
          const branch = footerData.getGitBranch();
          const pathText = `${theme.fg("dim", cwd)}${branch ? ` ${theme.fg("success", ` ${branch}`)}` : ""}`;
          const modelText = `${theme.fg("accent", modelLabel)}${thinking ? theme.fg("warning", thinking) : ""}`;
          const usage = ctx.getContextUsage();
          const context = usage?.tokens != null
            ? `${formatTokens(usage.tokens)}/${formatTokens(usage.contextWindow)} ${Math.round(usage.percent ?? 0)}%`
            : "ctx —";
          const tokenMetrics = `↑${formatTokens(input)} ↓${formatTokens(output)} $${cost.toFixed(3)}`;
          const metrics = [tokenMetrics, context]
            .join(theme.fg("dim", "  |  "));
          const extensions = footerData.getExtensionStatuses();
          const usageStatus = extensions.get("usage") ?? "";
          const quota = model?.provider === "openai-codex"
            ? codexQuota(usageStatus, theme)
            : undefined;
          const mcpStatus = extensions.get("mcp") ?? "";
          const otherStatuses = [...extensions.entries()]
            .filter(([key]) => key !== "usage" && key !== "mcp")
            .map(([, value]) => value);
          const firstLine = `${modelText}${theme.fg("dim", "  |  ")}${metrics}`;
          const usageLine = quota ?? (usageStatus ? theme.fg("accent", usageStatus) : "");
          const secondLine = [usageLine, ...otherStatuses].filter(Boolean).join(theme.fg("dim", "  ·  "));

          const lines = [pair(firstLine, pathText, width, Math.floor(width / 4))];
          if (secondLine || mcpStatus) lines.push(pair(secondLine, mcpStatus, width, Math.floor(width / 3)));
          return lines;
        },
      };
    });
  };

  pi.on("session_start", (_event, ctx) => install(ctx));
}
