import { AiCapability, AiImageInput, AiModelConfig, AiProtocol, AiProviderConfig } from '../../../domain/model/AiModels';
import { AiImageModels, AiImageRequest, AiImageResult } from '../../../domain/model/AiImageModels';
import { AiImageGateway } from '../../../domain/gateway/AiImageGateway';
import { OkHttpClient, OkHttpClientBuilder } from '../../../help/http/OkHttpClient';
import { Request, RequestBuilder } from '../../../help/http/Request';
import { Response } from '../../../help/http/Response';
import { MediaType } from '../../../help/http/MediaType';
import { MultipartBodyBuilder, RequestBody } from '../../../help/http/RequestBody';
import { aiRequestHeaders } from './AiHandlerSupport';
import { JsonWriter, jsonArray, jsonObject, jsonString } from './AiSseUtils';
import { KeyRotator } from './AiRetryUtils';
import { util } from '@kit.ArkTS';

/**
 * 图像生成/编辑传输层。上游：app/src/main/java/io/legado/app/data/repository/ai/AiImageRepository.kt（174 行）。
 *
 * 1:1 面：generate(request) 一个入口；7 个图像协议的 path/body 组装、endpointPath 覆盖与校验、
 * 每种协议的 payload 解析、48MB 上限、Gemini 走 x-goog-api-key 其余走 Bearer（KeyRotator 取当前 key）、
 * provider 自定义头用 aiRequestHeaders 合并——全部逐条对应上游 imageWireRequest / imagePayload。
 *
 * 形态差异（平台原因）：
 *  1. 上游 execute 是 enqueue + suspendCancellableCoroutine，边读边卡 48MB；本端 Call.await() 拿完整
 *     ResponseBody 再卡上限（help/http 没有流式 body 入口），峰值内存可能到响应体大小，语义上限不变；
 *  2. 上游失败一律 require/check（IllegalArgumentException/IllegalStateException），本端统一 throw new Error
 *     （ArkTS 无对应异常类，调用方按 reject 处理）；
 *  3. 上游 lazy 客户端在首次调用时构建，本端构造期构建（参数只依赖 suppliedClient，无副作用）。
 */
const MAX_RESPONSE_BYTES: number = 48 * 1024 * 1024;
/** 上游写死的画幅 */
const IMAGE_SIZE: string = '1024x1024';

/** 上游 private data class ImagePayload(val base64: String?, val url: String?) */
class ImagePayload {
  readonly base64: string | null;
  readonly url: string | null;

  constructor(base64: string | null = null, url: string | null = null) {
    this.base64 = base64;
    this.url = url;
  }
}

/** 上游 imageWireRequest 里 when 返回的 Pair<path, body> */
class WireSpec {
  readonly path: string;
  readonly body: RequestBody;

  constructor(path: string, body: RequestBody) {
    this.path = path;
    this.body = body;
  }
}

export class AiImageRepository implements AiImageGateway {
  private readonly client: OkHttpClient;

  constructor(suppliedClient: OkHttpClient | null = null) {
    const builder: OkHttpClientBuilder = suppliedClient === null
      ? OkHttpClient.builder() : suppliedClient.newBuilder();
    builder.connectTimeout(15000).writeTimeout(60000).readTimeout(180000).callTimeout(240000)
      .retryOnConnectionFailure(false);
    this.client = builder.build();
  }

  /** 上游 override suspend fun generate(request): AiImageResult */
  async generate(request: AiImageRequest): Promise<AiImageResult> {
    const wire: Request = imageWireRequest(request);
    const text: string = await this.executeText(wire);
    const root: Record<string, Object> | null = parseImageJson(text);
    if (root === null) {
      throw new Error('Image service returned invalid JSON');
    }
    const protocol: string = imageProtocolOf(request);
    const payload: ImagePayload = imagePayload(root, protocol);
    let bytes: Uint8Array | null = null;
    if (payload.base64 !== null) {
      if (payload.base64.length > MAX_RESPONSE_BYTES) {
        throw new Error('Generated image is too large');
      }
      bytes = new util.Base64Helper().decodeSync(payload.base64);
    } else if (payload.url !== null) {
      if (!payload.url.startsWith('https://')) {
        throw new Error('Image service returned an unsupported URL');
      }
      // 凭据与自定义头绝不能带到生成图的第三方 host：这里用裸请求（与上游一致）
      bytes = await this.executeBytes(Request.builder().url(payload.url).build());
    }
    if (bytes === null) {
      throw new Error('Image service returned no image');
    }
    if (bytes.length === 0) {
      throw new Error('Image service returned an empty image');
    }
    return new AiImageResult(bytes);
  }

  private async executeText(request: Request): Promise<string> {
    const response: Response = await this.client.newCall(request).await();
    try {
      if (!response.isSuccessful()) {
        throw new Error('Image service HTTP ' + String(response.code));
      }
      return response.body.string();
    } finally {
      response.close();
    }
  }

  private async executeBytes(request: Request): Promise<Uint8Array> {
    const response: Response = await this.client.newCall(request).await();
    try {
      if (!response.isSuccessful()) {
        throw new Error('Image service HTTP ' + String(response.code));
      }
      const bytes: Uint8Array = response.body.bytes();
      if (bytes.length > MAX_RESPONSE_BYTES) {
        throw new Error('Image response is too large');
      }
      return bytes;
    } finally {
      response.close();
    }
  }
}

/** 上游 internal fun imageWireRequest(request): Request */
export function imageWireRequest(request: AiImageRequest): Request {
  const model: AiModelConfig = request.model;
  const provider: AiProviderConfig = model.provider;
  const protocol: string = imageProtocolOf(request);
  const capability: string = request.image === null ? AiCapability.IMAGE_GENERATION : AiCapability.IMAGE_EDITING;
  if (model.capabilities.indexOf(capability) < 0) {
    throw new Error('The model does not have the required image output capability');
  }
  if (request.prompt.trim().length === 0 || request.prompt.length > 32000) {
    throw new Error('Invalid image prompt');
  }
  if (provider.baseUrl.trim().length === 0 || model.modelId.trim().length === 0) {
    throw new Error('Image provider configuration is incomplete');
  }
  const keyRotator: KeyRotator = new KeyRotator(provider.apiKey);
  const spec: WireSpec = buildSpec(request, protocol);
  const endpointOverride: string | null = request.endpointPath;
  const endpoint: string = endpointOverride !== null && endpointOverride.trim().length > 0
    ? endpointOverride : spec.path;
  if (!endpoint.startsWith('/') || endpoint.startsWith('//') || endpoint.indexOf('?') >= 0
    || endpoint.indexOf('#') >= 0 || endpoint.indexOf('..') >= 0) {
    throw new Error('Invalid image endpoint path');
  }
  const nativeHeaders: Map<string, string> = new Map<string, string>();
  if (protocol === AiProtocol.GEMINI_IMAGES || protocol === AiProtocol.GEMINI_IMAGES_LEGACY) {
    nativeHeaders.set('x-goog-api-key', keyRotator.currentKey());
  } else {
    nativeHeaders.set('Authorization', 'Bearer ' + keyRotator.currentKey());
  }
  const headers: Map<string, string> = aiRequestHeaders(provider, null, nativeHeaders);
  const base: string = provider.baseUrl.trim().replace(/\/+$/, '');
  let builder: RequestBuilder = Request.builder().url(base + endpoint).post(spec.body);
  const names: string[] = Array.from(headers.keys());
  for (const name of names) {
    const value: string | undefined = headers.get(name);
    if (value !== undefined) {
      builder = builder.header(name, value);
    }
  }
  return builder.build();
}

/** 上游 editProtocol(provider.protocol) ?: error(...) */
function imageProtocolOf(request: AiImageRequest): string {
  const protocol: string | null = AiImageModels.editProtocol(request.model.provider.protocol);
  if (protocol === null) {
    throw new Error('Unsupported image protocol');
  }
  return protocol;
}

/** 上游 when (protocol) { ... } 的 path/body 分支 */
function buildSpec(request: AiImageRequest, protocol: string): WireSpec {
  const model: AiModelConfig = request.model;
  const image: AiImageInput | null = request.image;
  if (protocol === AiProtocol.OPENAI_IMAGES) {
    if (image !== null) {
      const builder: MultipartBodyBuilder = new MultipartBodyBuilder();
      builder.setType(MediaType.toMediaType('multipart/form-data'));
      builder.addFormDataValue('model', model.modelId);
      builder.addFormDataValue('prompt', request.prompt);
      builder.addFormDataValue('size', IMAGE_SIZE);
      const imageBytes: Uint8Array = new util.Base64Helper().decodeSync(image.base64Data);
      builder.addFormDataPart('image', 'input.png',
        RequestBody.fromBytes(MediaType.toMediaType(image.mimeType), imageBytes));
      return new WireSpec('/images/edits', builder.build());
    }
    return new WireSpec('/images/generations', jsonBody(JsonWriter.obj([
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('prompt', JsonWriter.str(request.prompt)),
      JsonWriter.field('size', JsonWriter.str(IMAGE_SIZE)),
      JsonWriter.field('n', JsonWriter.num(1))
    ])));
  }
  if (protocol === AiProtocol.GEMINI_IMAGES) {
    const input: string[] = [];
    input.push(JsonWriter.obj([
      JsonWriter.field('type', JsonWriter.str('text')),
      JsonWriter.field('text', JsonWriter.str(request.prompt))
    ]));
    if (image !== null) {
      input.push(JsonWriter.obj([
        JsonWriter.field('type', JsonWriter.str('image')),
        JsonWriter.field('mime_type', JsonWriter.str(image.mimeType)),
        JsonWriter.field('data', JsonWriter.str(image.base64Data))
      ]));
    }
    return new WireSpec('/interactions', jsonBody(JsonWriter.obj([
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('store', JsonWriter.bool(false)),
      JsonWriter.field('input', JsonWriter.arr(input)),
      JsonWriter.field('response_format', JsonWriter.obj([
        JsonWriter.field('type', JsonWriter.str('image')),
        JsonWriter.field('mime_type', JsonWriter.str('image/png')),
        JsonWriter.field('aspect_ratio', JsonWriter.str('1:1'))
      ]))
    ])));
  }
  if (protocol === AiProtocol.GEMINI_IMAGES_LEGACY) {
    const trimmedId: string = model.modelId.startsWith('models/')
      ? model.modelId.substring('models/'.length) : model.modelId;
    if (!/^[A-Za-z0-9._-]+$/.test(trimmedId)) {
      throw new Error('Invalid Gemini model ID');
    }
    const parts: string[] = [];
    parts.push(JsonWriter.obj([JsonWriter.field('text', JsonWriter.str(request.prompt))]));
    if (image !== null) {
      parts.push(JsonWriter.obj([
        JsonWriter.field('inlineData', JsonWriter.obj([
          JsonWriter.field('mimeType', JsonWriter.str(image.mimeType)),
          JsonWriter.field('data', JsonWriter.str(image.base64Data))
        ]))
      ]));
    }
    const contents: string[] = [];
    contents.push(JsonWriter.obj([
      JsonWriter.field('role', JsonWriter.str('user')),
      JsonWriter.field('parts', JsonWriter.arr(parts))
    ]));
    return new WireSpec('/models/' + trimmedId + ':generateContent', jsonBody(JsonWriter.obj([
      JsonWriter.field('contents', JsonWriter.arr(contents)),
      JsonWriter.field('generationConfig', JsonWriter.obj([
        JsonWriter.field('responseModalities', JsonWriter.arr([JsonWriter.str('TEXT'), JsonWriter.str('IMAGE')])),
        JsonWriter.field('imageConfig', JsonWriter.obj([JsonWriter.field('aspectRatio', JsonWriter.str('1:1'))]))
      ]))
    ])));
  }
  if (protocol === AiProtocol.SEEDREAM_IMAGES) {
    const fields: string[] = [
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('prompt', JsonWriter.str(request.prompt)),
      JsonWriter.field('size', JsonWriter.str('2K')),
      JsonWriter.field('response_format', JsonWriter.str('b64_json')),
      JsonWriter.field('stream', JsonWriter.bool(false)),
      JsonWriter.field('watermark', JsonWriter.bool(false)),
      JsonWriter.field('sequential_image_generation', JsonWriter.str('disabled'))
    ];
    if (image !== null) {
      fields.push(JsonWriter.field('image', JsonWriter.str(image.dataUrl())));
    }
    return new WireSpec('/images/generations', jsonBody(JsonWriter.obj(fields)));
  }
  if (protocol === AiProtocol.DASHSCOPE_IMAGES) {
    const content: string[] = [];
    if (image !== null) {
      content.push(JsonWriter.obj([JsonWriter.field('image', JsonWriter.str(image.dataUrl()))]));
    }
    content.push(JsonWriter.obj([JsonWriter.field('text', JsonWriter.str(request.prompt))]));
    const messages: string[] = [];
    messages.push(JsonWriter.obj([
      JsonWriter.field('role', JsonWriter.str('user')),
      JsonWriter.field('content', JsonWriter.arr(content))
    ]));
    return new WireSpec('/services/aigc/multimodal-generation/generation', jsonBody(JsonWriter.obj([
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('input', JsonWriter.obj([JsonWriter.field('messages', JsonWriter.arr(messages))])),
      JsonWriter.field('parameters', JsonWriter.obj([
        JsonWriter.field('n', JsonWriter.num(1)),
        JsonWriter.field('size', JsonWriter.str('1024*1024')),
        JsonWriter.field('prompt_extend', JsonWriter.bool(false))
      ]))
    ])));
  }
  if (protocol === AiProtocol.XAI_IMAGES) {
    const path: string = image === null ? '/images/generations' : '/images/edits';
    const fields: string[] = [
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('prompt', JsonWriter.str(request.prompt)),
      JsonWriter.field('n', JsonWriter.num(1)),
      JsonWriter.field('response_format', JsonWriter.str('b64_json'))
    ];
    if (image !== null) {
      fields.push(JsonWriter.field('image', JsonWriter.obj([
        JsonWriter.field('url', JsonWriter.str(image.dataUrl())),
        JsonWriter.field('type', JsonWriter.str('image_url'))
      ])));
    }
    return new WireSpec(path, jsonBody(JsonWriter.obj(fields)));
  }
  if (protocol === AiProtocol.SILICONFLOW_IMAGES) {
    const fields: string[] = [
      JsonWriter.field('model', JsonWriter.str(model.modelId)),
      JsonWriter.field('prompt', JsonWriter.str(request.prompt))
    ];
    if (image === null) {
      fields.push(JsonWriter.field('image_size', JsonWriter.str(IMAGE_SIZE)));
    } else {
      fields.push(JsonWriter.field('image', JsonWriter.str(image.dataUrl())));
    }
    return new WireSpec('/images/generations', jsonBody(JsonWriter.obj(fields)));
  }
  throw new Error('Unsupported image protocol');
}

/** 上游 GSON.toJson(value).toRequestBody(application/json) */
function jsonBody(value: string): RequestBody {
  return RequestBody.create(MediaType.toMediaType('application/json'), value);
}

/** 上游 JsonObject.getAsJsonObject(name)：这里是安全降级版 */
function asObject(value: Object | undefined): Record<string, Object> | null {
  if (value === undefined || value === null || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, Object>;
}

function arrayAt(obj: Record<string, Object> | null, name: string): Object[] {
  const value: Object[] | null = jsonArray(obj, name);
  return value === null ? [] : value;
}

/** 上游 JsonParser.parseString(text).asJsonObject（坏 JSON 返回 null） */
function parseImageJson(text: string): Record<string, Object> | null {
  try {
    const parsed: Object = JSON.parse(text) as Object;
    if (parsed === null || Array.isArray(parsed)) {
      return null;
    }
    return parsed as Record<string, Object>;
  } catch (err) {
    return null;
  }
}

function isSupportedImageMime(mime: string | null): boolean {
  return mime === 'image/png' || mime === 'image/jpeg' || mime === 'image/webp';
}

/** 上游 internal fun imagePayload(root, protocol): ImagePayload */
function imagePayload(root: Record<string, Object> | null, protocol: string): ImagePayload {
  if (protocol === AiProtocol.GEMINI_IMAGES) {
    const status: string | null = jsonString(root, 'status');
    if (status !== null && status !== 'completed') {
      throw new Error('Image interaction did not complete');
    }
    const steps: Object[] = arrayAt(root, 'steps');
    for (const step of steps) {
      const stepObj: Record<string, Object> | null = asObject(step);
      if (stepObj === null || jsonString(stepObj, 'type') !== 'model_output') {
        continue;
      }
      const content: Object[] = arrayAt(stepObj, 'content');
      for (const part of content) {
        const partObj: Record<string, Object> | null = asObject(part);
        if (partObj === null || jsonString(partObj, 'type') !== 'image') {
          continue;
        }
        if (!isSupportedImageMime(jsonString(partObj, 'mime_type'))) {
          throw new Error('Unsupported output image format');
        }
        return new ImagePayload(jsonString(partObj, 'data'), jsonString(partObj, 'uri'));
      }
    }
    throw new Error('Gemini returned no output image (possibly blocked or text-only)');
  }
  if (protocol === AiProtocol.GEMINI_IMAGES_LEGACY) {
    const candidates: Object[] = arrayAt(root, 'candidates');
    for (const candidate of candidates) {
      const candidateObj: Record<string, Object> | null = asObject(candidate);
      if (candidateObj === null) {
        continue;
      }
      const contentObj: Record<string, Object> | null = jsonObjectSafe(candidateObj, 'content');
      const parts: Object[] = arrayAt(contentObj, 'parts');
      for (const part of parts) {
        const partObj: Record<string, Object> | null = asObject(part);
        if (partObj === null) {
          continue;
        }
        const thought: Object | undefined = partObj['thought'];
        if (typeof thought === 'boolean' && (thought as boolean)) {
          continue;
        }
        let inline: Record<string, Object> | null = asObject(partObj['inlineData']);
        if (inline === null) {
          inline = asObject(partObj['inline_data']);
        }
        if (inline === null) {
          continue;
        }
        let mime: string | null = jsonString(inline, 'mimeType');
        if (mime === null) {
          mime = jsonString(inline, 'mime_type');
        }
        if (!isSupportedImageMime(mime)) {
          throw new Error('Unsupported output image format');
        }
        return new ImagePayload(jsonString(inline, 'data'), null);
      }
    }
    throw new Error('Gemini returned no output image (possibly blocked or text-only)');
  }
  if (protocol === AiProtocol.DASHSCOPE_IMAGES) {
    const output: Record<string, Object> | null = jsonObjectSafe(root, 'output');
    const choices: Object[] = arrayAt(output, 'choices');
    for (const choice of choices) {
      const choiceObj: Record<string, Object> | null = asObject(choice);
      const message: Record<string, Object> | null = jsonObjectSafe(choiceObj, 'message');
      const content: Object[] = arrayAt(message, 'content');
      for (const part of content) {
        const partObj: Record<string, Object> | null = asObject(part);
        const image: string | null = jsonString(partObj, 'image');
        if (image === null) {
          continue;
        }
        if (image.startsWith('data:image/')) {
          const index: number = image.indexOf(';base64,');
          return new ImagePayload(index >= 0 ? image.substring(index + ';base64,'.length) : image, null);
        }
        return new ImagePayload(null, image);
      }
    }
    throw new Error('DashScope returned no image');
  }
  if (protocol === AiProtocol.SILICONFLOW_IMAGES) {
    const images: Object[] = arrayAt(root, 'images');
    if (images.length > 0) {
      const first: Record<string, Object> | null = asObject(images[0]);
      return new ImagePayload(null, jsonString(first, 'url'));
    }
    throw new Error('SiliconFlow returned no image');
  }
  const data: Object[] = arrayAt(root, 'data');
  if (data.length > 0) {
    const first: Record<string, Object> | null = asObject(data[0]);
    return new ImagePayload(jsonString(first, 'b64_json'), jsonString(first, 'url'));
  }
  throw new Error('Image service returned no image');
}

/** jsonObject 的别名（避免与上面 asObject 语义混淆：这个按字段名取子对象） */
function jsonObjectSafe(obj: Record<string, Object> | null, name: string): Record<string, Object> | null {
  return jsonObject(obj, name);
}
