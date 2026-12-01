/**
 * MangaPaddleModelCatalog —— 上游 MangaPaddleModelCatalog.kt（61 行）逐项复刻。
 * 权重文件名 / URL / 字节数 / sha256 全部逐字搬运；修订与校验和是钉死的，换权重必须新开存储与缓存版本号。
 * 形态差异：internal object -> 全静态类；`val files: Map<...> = mapOf(...)` -> 惰性构建的 Map
 * （ArkTS 静态字段初始化顺序不可依赖，改成 files() 首次访问时构建并缓存，语义等价）；
 * `engine.downloadable` / `engine.sourceLanguages` -> MangaOcrEngine.ets 的导出函数
 * mangaLocalOcrEngineDownloadable / mangaLocalOcrEngineSourceLanguages（枚举挂不了成员，产品既定形态）。
 */
import { MangaLocalOcrEngine, mangaLocalOcrEngineDownloadable, mangaLocalOcrEngineSourceLanguages } from '../../../../domain/model/manga/MangaOcrEngine';

/** 一个钉死版本的权重文件（上游 internal data class MangaOcrModelFile）。 */
export class MangaOcrModelFile {
  readonly name: string;
  readonly url: string;
  readonly bytes: number;
  readonly sha256: string;

  constructor(name: string, url: string, bytes: number, sha256: string) {
    this.name = name;
    this.url = url;
    this.bytes = bytes;
    this.sha256 = sha256;
  }
}

const V5_DET: string = 'https://huggingface.co/PaddlePaddle/PP-OCRv5_mobile_det_onnx/resolve/e6f4fa85f00e168c862bc462aebca69eef9b3d3d';
const V5_REC: string = 'https://huggingface.co/PaddlePaddle/PP-OCRv5_mobile_rec_onnx/resolve/ed152b8b495f84de93cda5709d768548a9127622';
const V6_DET: string = 'https://huggingface.co/PaddlePaddle/PP-OCRv6_small_det_onnx/resolve/28fe5895c24fd108c19eb3e8479f4ab385fbfc62';
const V6_SMALL: string = 'https://huggingface.co/PaddlePaddle/PP-OCRv6_small_rec_onnx/resolve/b8f84f0b80c529de40b4fbb3544b84fa7233a513';
const V6_MEDIUM: string = 'https://huggingface.co/PaddlePaddle/PP-OCRv6_medium_rec_onnx/resolve/50c7eacafc52fa7bcf4194e8cd08e46f8558504b';
const V6_MANGA: string = 'https://huggingface.co/fumetodev/PP-OCRv6_small_rec_manga_ONNX/resolve/1ef01f78c59f6f66389c9722fd2d0ab761680ea9';

export class MangaPaddleModelCatalog {
  private static cachedFiles: Map<MangaLocalOcrEngine, MangaOcrModelFile[]> | null = null;

  private static v6Det(): MangaOcrModelFile {
    return new MangaOcrModelFile('det.onnx', V6_DET + '/inference.onnx', 9880512,
      'd73e0058b7a8086bbd57f3d10b8bcd4ff95363f67e06e2762b5e814fe9c9410e');
  }

  private static v6Keys(): MangaOcrModelFile {
    return new MangaOcrModelFile('keys.yml', V6_SMALL + '/inference.yml', 150579,
      'ab078671bb49f06228eadccd34f1bb501e157f7a047095ffb943ba81512c77d1');
  }

  private static v5Det(): MangaOcrModelFile {
    return new MangaOcrModelFile('det.onnx', V5_DET + '/inference.onnx', 4826518,
      'a431985659dc921974177a95adcfbb90fd9e51989a5e04d70d0b75f597b6e61d');
  }

  /** 上游 val files: Map<MangaLocalOcrEngine, List<MangaOcrModelFile>>（见文件头惰性构建说明）。 */
  static files(): Map<MangaLocalOcrEngine, MangaOcrModelFile[]> {
    if (MangaPaddleModelCatalog.cachedFiles !== null) {
      return MangaPaddleModelCatalog.cachedFiles;
    }
    const map = new Map<MangaLocalOcrEngine, MangaOcrModelFile[]>();
    map.set(MangaLocalOcrEngine.PADDLE_V5, [
      new MangaOcrModelFile('det.onnx', V5_DET + '/inference.onnx', 4826518,
        'a431985659dc921974177a95adcfbb90fd9e51989a5e04d70d0b75f597b6e61d'),
      new MangaOcrModelFile('rec.onnx', V5_REC + '/inference.onnx', 16534782,
        'da72dc72ca4dc220df0dfde68c1dedc31c58d3e76a25871122e5056227d50092'),
      new MangaOcrModelFile('keys.yml', V5_REC + '/inference.yml', 148345,
        '5dfeb2777f6d0db8177d8128a8acfcf6e6276dc4ac73ea3bf0dc06d6a5e85d8e'),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V5_KOREAN, [
      MangaPaddleModelCatalog.v5Det(),
      new MangaOcrModelFile('rec.onnx',
        'https://huggingface.co/PaddlePaddle/korean_PP-OCRv5_mobile_rec_onnx/resolve/5c6f574b8e2230adf4287b33e736d71b9fabd28e/inference.onnx',
        13418787, '92f0b7785e64fc9090106a241cf4c1eb97472824558272751b88a2a4476d3a08'),
      new MangaOcrModelFile('keys.yml',
        'https://huggingface.co/PaddlePaddle/korean_PP-OCRv5_mobile_rec_onnx/resolve/5c6f574b8e2230adf4287b33e736d71b9fabd28e/inference.yml',
        96039, 'f757fa1c40e99edcf27e9cce879b93eb2a51fa46f5ef39095689b8c37dd75998'),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V5_ESLAV, [
      MangaPaddleModelCatalog.v5Det(),
      new MangaOcrModelFile('rec.onnx',
        'https://huggingface.co/PaddlePaddle/eslav_PP-OCRv5_mobile_rec_onnx/resolve/9a32171fc5718746875e1a261818884517975013/inference.onnx',
        7887627, 'b3018ef2b09a0250b6e0c8e871c927098363e5fd4df890cc68e8358eb0aaf1bd'),
      new MangaOcrModelFile('keys.yml',
        'https://huggingface.co/PaddlePaddle/eslav_PP-OCRv5_mobile_rec_onnx/resolve/9a32171fc5718746875e1a261818884517975013/inference.yml',
        4538, '025039bac23eb4a308efcefa4d58eab3af440767815c6ba6938468bf6353ee5a'),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V6_TINY, [
      new MangaOcrModelFile('det.onnx',
        'https://huggingface.co/PaddlePaddle/PP-OCRv6_tiny_det_onnx/resolve/2ba1506c0380b8f0b03dd142459aac66d4421f6c/inference.onnx',
        1780590, '193bab7a04fca699a6c82e6abb5b81bdb28177f0abd4062552b04908dafb19f8'),
      new MangaOcrModelFile('rec.onnx',
        'https://huggingface.co/PaddlePaddle/PP-OCRv6_tiny_rec_onnx/resolve/2612ab37152ae0a677521bae4e1e3d4fb4cf7c30/inference.onnx',
        4462639, '9ef676d6ed3c88256a2d92c640c44f25b0c40947e111b14b8be8f594091563e6'),
      new MangaOcrModelFile('keys.yml',
        'https://huggingface.co/PaddlePaddle/PP-OCRv6_tiny_rec_onnx/resolve/2612ab37152ae0a677521bae4e1e3d4fb4cf7c30/inference.yml',
        55571, '66170210bad538e83fff3c4a3867e547d6bf20b50d64b20347c4b913f3034ea1'),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V6_SMALL, [
      MangaPaddleModelCatalog.v6Det(),
      new MangaOcrModelFile('rec.onnx', V6_SMALL + '/inference.onnx', 21159378,
        '5435fd747c9e0efe15a96d0b378d5bd157e9492ed8fd80edf08f30d02fa24634'),
      MangaPaddleModelCatalog.v6Keys(),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V6_MEDIUM, [
      MangaPaddleModelCatalog.v6Det(),
      new MangaOcrModelFile('rec.onnx', V6_MEDIUM + '/inference.onnx', 76554979,
        '9c09abf0957f7968c7586464b7397b84ad2387a0497a351af40e9acc71b673ba'),
      new MangaOcrModelFile('keys.yml', V6_MEDIUM + '/inference.yml', 150580,
        '991b700facf5b50a7de193468207d5f4255b538dde0d312ae3b7c7a9b6873129'),
    ]);
    map.set(MangaLocalOcrEngine.PADDLE_V6_MANGA, [
      MangaPaddleModelCatalog.v6Det(),
      new MangaOcrModelFile('rec.onnx', V6_MANGA + '/ppocr-rec-v6-small-manga.onnx', 21143614,
        'c5cc5038a98c3df3e2d37de5716f603e2b0bcd3536c74078fdd91876a48a25ef'),
      MangaPaddleModelCatalog.v6Keys(),
    ]);
    MangaPaddleModelCatalog.cachedFiles = map;
    return map;
  }

  static directory(engine: MangaLocalOcrEngine): string {
    if (engine === MangaLocalOcrEngine.ML_KIT) {
      throw new Error('ML Kit has no downloadable model set');
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V5_KOREAN) {
      return 'pp-ocrv5-korean-v1';
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V5_ESLAV) {
      return 'pp-ocrv5-eslav-v1';
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V6_TINY) {
      return 'pp-ocrv6-tiny-v1';
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V5) {
      return 'pp-ocrv5-mobile-v1';
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V6_SMALL) {
      return 'pp-ocrv6-small-v1';
    }
    if (engine === MangaLocalOcrEngine.PADDLE_V6_MEDIUM) {
      return 'pp-ocrv6-medium-v1';
    }
    return 'pp-ocrv6-manga-v1';
  }

  static supports(engine: MangaLocalOcrEngine, language: string): boolean {
    return mangaLocalOcrEngineDownloadable(engine) && mangaLocalOcrEngineSourceLanguages(engine).indexOf(language) >= 0;
  }
}
