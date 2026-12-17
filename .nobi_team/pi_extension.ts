// 小队工作台只允许一次推理。模型注册和请求过滤放在同一个扩展里，
// 若扩展没有成功加载，Pi 找不到这个提供方，无法用默认配置发出请求。
import type { ExtensionAPI } from "./runtime/node_modules/@earendil-works/pi-coding-agent/dist/index.js"

export default function workbench(pi: ExtensionAPI) {
  const provider = JSON.parse(process.env.NOBI_PI_PROVIDER!)
  const model = provider.models[0]
  let content: unknown
  let status = 0
  const reported: Record<string, boolean> = {}

  // 题面、图像在 stdin 中整体传输，Pi 无需解读命令、附件路径或项目文件。
  pi.on("input", event => {
    content = JSON.parse(event.text)
    return { action: "transform", text: "小队工作台任务" }
  })

  pi.on("before_provider_request", () => {
    if (content == null) process.exit(64)
    const request = {
      model: model.id,
      messages: [{ role: "user", content }],
      thinking: { type: "enabled" },
      reasoning_effort: "max",
      max_tokens: model.maxTokens,
      stream: true,
      stream_options: { include_usage: true },
    }
    content = undefined
    return request
  })

  pi.on("after_provider_response", event => { status = event.status })
  pi.on("provider_stream_event", event => {
    // Pi 将缺失的计数默认填为 0。只记录服务端是否真的返回过各个计数。
    const usage = (event.data as any)?.usage
    if (!usage) return
    const counts = {
      input: usage.prompt_tokens,
      output: usage.completion_tokens,
      cache: usage.prompt_tokens_details?.cached_tokens ?? usage.prompt_cache_hit_tokens ?? usage.cached_tokens,
      thinking: usage.completion_tokens_details?.reasoning_tokens ?? usage.reasoning_tokens,
    }
    for (const [key, value] of Object.entries(counts)) {
      if (Number.isSafeInteger(value) && value >= 0) reported[key + "Reported"] = true
    }
  })
  pi.on("message_end", event => {
    const msg = event.message
    if (msg.role !== "assistant") return
    return { message: {
      ...msg,
      content: msg.content.filter(part => part.type === "text"),
      workbench: { status, ...reported },
    } }
  })

  pi.registerProvider("nobi-workbench", provider)
}
