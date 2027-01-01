#!/usr/bin/env node
// cases/repoimpl-wave1/src/prepare.mjs —— stages[0]：把被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 复制集/替换规则与 README「证据边界」一致：真身 8 Impl + 2 小件 + DAO 契约 + 实体 + 领域模型；
// AppDatabase 落 case 替身（顺序语义）；import 无扩展名补 .ts；enum 机械展开。
// fail-closed：任一被测文件缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
// 产品依赖显式钉的共享断言（#459）：判据单源 = scripts/check-case-pin-drift.mjs 头部 + scripts/case-product-pin.mjs
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

// 产品真身 sha 钉（#459 补钉；钉形①：路径一行、sha 下一行）。sha 于 2026-12-16 在 origin/main `95383bf` 实算。
// 只钉产品真身 .ets；COPY_SET 第二列是 case 镜像 .ts（不落产品树、非产品依赖，不进钉集）。
const PRODUCT_PINS = [
  ['entry/src/main/ets/data/BookGroupRepository.ets',
   '9987e8a8863c3eee7919df57eae05530988accb3b317b4f20c8bbcac5133e9d4'],
  ['entry/src/main/ets/data/dao/BookGroupDao.ets',
   '6352909ad56533b53ac625bb8831d128ceb5237e17d4981ca300eeee7aa87621'],
  ['entry/src/main/ets/data/dao/BookmarkDao.ets',
   '0491fac2a36380d839ada15b6044b4532fda423afc30089d8c766c40b4beb268'],
  ['entry/src/main/ets/data/dao/ChapterSpeechDao.ets',
   '2d45dd7e29d6309d1711555f26664968aabd31f58d57fd2d8e48ba5f035aa986'],
  ['entry/src/main/ets/data/dao/DictRuleDao.ets',
   '748c619f36cf1acb3393a24d817b7051323c0d0559f247be2a0ab2a74c6dc24c'],
  ['entry/src/main/ets/data/dao/HighlightTagRuleDao.ets',
   '1c0442ac9e76e6689ca7d70fcac7b121750a0a03e49235c3e6a6a3b585234ed4'],
  ['entry/src/main/ets/data/dao/HomepageCustomSetDao.ets',
   'c3a80a36c061a938bf36b2403e5f6778e76a9b669c02b7f62b90d27f64e22e85'],
  ['entry/src/main/ets/data/dao/HomepageModuleDao.ets',
   '4aa7cbdff285d8ec59c3c99fc4e4aab8045c73a90fb16b19d542d9e11dd6b2f8'],
  ['entry/src/main/ets/data/dao/HttpTTSDao.ets',
   '17b811be21891eec65d061d1f823fca66e3ba2a1a8e15b1fcda3a0f3b932aa87'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets',
   'bd8fc8641fd490a53b5de1f3ffe33d3ee016bb7dc7afc87781bf5af8c06002d0'],
  ['entry/src/main/ets/data/dao/ReplaceRuleDao.ets',
   '49571ab9fcd4d0ac0606947d5c14d325b7bb6636d0976b71a9fe1f20da66581c'],
  ['entry/src/main/ets/data/dao/RssArticleDao.ets',
   '8da65e869a34c9614a1a5c1ba52836612bdad66f585e242de9d28d1ea55bd717'],
  ['entry/src/main/ets/data/dao/RssReadRecordDao.ets',
   '1d28edce34c3b3a404901c920508e512cf63c1f2c4996bf6bfe9040f09c75646'],
  ['entry/src/main/ets/data/dao/RssStarDao.ets',
   '7e93cc8b3385ef480a06199edfc131dfff5f31301c359e6a86a2123f1db6dcf2'],
  ['entry/src/main/ets/data/dao/RuleSubDao.ets',
   '173ddc6994b663bef04f024d60da8c8c807c1f4a48341bd24653e972a54b5ba7'],
  ['entry/src/main/ets/data/dao/TagGroupRuleDao.ets',
   '66803217484c61e157090011465eda04447deb4b8fdaf161887bb317b2088218'],
  ['entry/src/main/ets/data/dao/TxtTocRuleDao.ets',
   'f4f91cb3b1f97cfbf907e157aa0bdaea8ae29276681cbe9e9a75255f735ac0ba'],
  ['entry/src/main/ets/data/entities/BookGroup.ets',
   '7ad8ce88ccf63cf696add212db265e05ec348c38439794308e2e1415e5634444'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets',
   'bb0f2b7238c0f473aecb1f59084c7eb23735aaa16ed4ff657aa1a5934410ef65'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets',
   'ab6ba22cd0b15fb6bdc7ab6dc464f32d1f54199e0e3d0558829f170757fbf994'],
  ['entry/src/main/ets/data/entities/Bookmark.ets',
   '2104725c75ecb9b2b71b1e73bf743ea8cd625801d195e82b3c6d294b45f1290c'],
  ['entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ets',
   '7fc1314678f91cac448e582865b7c9b4abadbb4017f58b373b159a8a9819fe45'],
  ['entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ets',
   '250d78c592372d0a3c95117c94ee31f7bcb1b839eba2d9b7c26c5c3f33d70ddf'],
  ['entry/src/main/ets/data/entities/DictRule.ets',
   'bdd6960d3273ab428ea3f12d6740a781c28918c07ad95e9006c3cd0293c93624'],
  ['entry/src/main/ets/data/entities/HighlightTagRule.ets',
   '3c747e001176570340a15f22dcbae43ccac6b7af411666205532e6acd46b8079'],
  ['entry/src/main/ets/data/entities/HomepageCustomSet.ets',
   '904f72bd8f4aa13b8d7a1ab7fb0ff4d4c36b4a9e19f39e17dac8fa46c072ede5'],
  ['entry/src/main/ets/data/entities/HomepageModule.ets',
   '7be864ab410a6bf20b5666f03aa24177fdca949b7e07aba4fde9530a573dd20d'],
  ['entry/src/main/ets/data/entities/HttpTTS.ets',
   '6a7ac9628dcace059e7f42546e47113faf598eefc710b7db165f55a0ebc8636e'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets',
   '9060371d151b20cc33c7da25743fcfdafb3986639413ce0b656c315eb225e235'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets',
   '15bbb3ab2f2853b58b353760f1de57804f8f88751c9693a7dcfe3a7f86249fe4'],
  ['entry/src/main/ets/data/entities/RssArticle.ets',
   'c3289dcc623097221743a3b7e9bb14846953a2a37c058f046814377e86790f4d'],
  ['entry/src/main/ets/data/entities/RssReadRecord.ets',
   '4b004308155c9f6462125e35d3dbc34f3214ade40447fbf5725471b9b7a949f8'],
  ['entry/src/main/ets/data/entities/RssStar.ets',
   'b4aba56f310f3b2667997e7dd55bff8bc46961d5e50cac50edd8818729d18ae7'],
  ['entry/src/main/ets/data/entities/RuleSub.ets',
   '7ef31884a22b7b43491e307cd14f47788bccc9d644c593cf8b4694584de4937c'],
  ['entry/src/main/ets/data/entities/TagGroupRule.ets',
   '1f17256040a29a7aee650432edf6b6d54bcc9b387fac3ebd570dea14e11f6015'],
  ['entry/src/main/ets/data/entities/TxtTocRule.ets',
   'b0958b5af9ddd00165534d9b023158f202d740b217b538747af77c920a1d00fc'],
  ['entry/src/main/ets/data/repository/BookGroupRepositoryImpl.ets',
   '3deb87edf109c4dfa112767f312981c35d1b80c912774d3d6e2c7b50b853f6aa'],
  ['entry/src/main/ets/data/repository/BookmarkRepository.ets',
   '698339326a187e14170b3588a292405ebd6f210bf8a6b6cfb27fd0e1a6392550'],
  ['entry/src/main/ets/data/repository/BookmarkRepositoryImpl.ets',
   '57927e65cd27d3390f464ed1d907c38a67457e9ec49bbb12d8655450e0e57e62'],
  ['entry/src/main/ets/data/repository/BookshelfRepository.ets',
   'bb62b649f185fbbaae2686212f799012283188bcea298eca328d86879fe2d990'],
  ['entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ets',
   '48b317bfcbceeadcb588424e38caa6c2766bdb366bf015a45c4a79315ff5270e'],
  ['entry/src/main/ets/utils/StringExtensions.ets',
   'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/kt/KtText.ets',
   '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/Charsets.ets',
   'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepository.ets',
   '4851bf5c5edf8aad4e967ef8c00fb1926d0b72aaec872f9ef927868cb1f9b468'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepositoryImpl.ets',
   '4490adb3701128297ee47d7ec1d6f10bec41c304f4a93017c4dba88c918aff3b'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepository.ets',
   '52485e3865c2121d1928758e0e2805eeed86b52291f38e2f7ffeadc5cb35dfb3'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepositoryImpl.ets',
   '9d1f25be5643df6634a522e24e2cebe4153cafa48ce2768086890723e39826ea'],
  ['entry/src/main/ets/data/repository/DictRuleRepository.ets',
   'b0236378322e0b42c073b27ac3ecd75f47737b77802c6382240044251d5f358a'],
  ['entry/src/main/ets/data/repository/DictRuleRepositoryImpl.ets',
   'e25a81d49616a1f653f3d0212895e3dd9180f571eb8864ea2214920b69a245c2'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepository.ets',
   '93fd3f8ce89b6d99a267d209f123302bc2845431731f338c89a0a5856e8afad5'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepositoryImpl.ets',
   '3cd71737890e2382c24b25aed99d7eea75e85c8c87d55e97edfb3291a0c4b3a4'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepository.ets',
   '4a358f2cc72f7774de053f500e935a187e0b963bdd2340a256b8941486fb53b1'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepositoryImpl.ets',
   'b3ec0541f349a2396798831752a022c4a0027cd9ed81a0471f77279e73e06643'],
  ['entry/src/main/ets/data/repository/HttpTtsRepository.ets',
   '9eec497445ee2b1aa921b28e0cac276761d129fa439f5f13cb138ac0a9b342c4'],
  ['entry/src/main/ets/data/repository/HttpTtsRepositoryImpl.ets',
   'ec9c9d4afbb51dd5c79741666c58c76fe52f6d2d1b062edbbfc0cd1c0575a9d3'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepository.ets',
   '7bcf34b1abe18be035c84a25c9bb7b7c3fb2e04781173c392be4dfcd19de80a1'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ets',
   '0b90de3fbaf2b0dad18535d828f0ead53e868446f15a6cdd14ab0ce3f384a2c3'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepository.ets',
   '1c573bef249f80090bd7190ca629e4ae6eb0902590d8deb00e89775ec6d8e932'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepositoryImpl.ets',
   '311516f8428c8b53493e65513c87d167ea025e62beb1279c7f1cd47eb393f052'],
  ['entry/src/main/ets/data/repository/RssArticleRepository.ets',
   '4ff520e45e5815523c1276541a0a9f6623ed5c42f6b78fd2255060cf07e10458'],
  ['entry/src/main/ets/data/repository/RssArticleRepositoryImpl.ets',
   '2f5fd074d14dbdde0c157b7026a81d7b0f6a4b302ea578615ee096bc8c4b4a1d'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepository.ets',
   'def3b88ed5fcc965eff2542d96dee1a55f70b5b3ac15694897637048bb078c96'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepositoryImpl.ets',
   '042f391e87c47796f6c5587364f85437d41cd59d665317b4d42fad9babc785f0'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepository.ets',
   '6b8504eb1ce4c09bb7045ed4e997803caeeb0ed75a15d8cdd0df045f82621a23'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepositoryImpl.ets',
   'eb1e2d7f76723ae524f3d6d94406499508dd0b2ca0c39a2f36c4091b3415dfcf'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepository.ets',
   '852fe2346c36144269403e39435c96395447ca27ff7f1412b41521ded9d8b1e1'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepositoryImpl.ets',
   'b2d98380b8b525f7144fb01a824aeeedab5eae3f01247ab409817e54b09357c5'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepository.ets',
   'ad3eb34b5e5fbba7597c96a90ea2971043d8cbee4a99c1c358ec1b0010b989e2'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepositoryImpl.ets',
   '167b018a0265e945697afa1396c4636102393d4475d8db1a11f6def73d66fa91'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepository.ets',
   '0a4d9c59d0d59c35837420c27c77ac180c8a8996705f49f5bbf8fbe0e9b3ff96'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepositoryImpl.ets',
   'ec2756f1d1ddbfec4fc91fd2e9c0a0b9e7e76a2749477300384feaf9c67b45e3'],
  ['entry/src/main/ets/domain/gateway/DatabaseMaintenanceGateway.ets',
   'e1854d42627e99dee419f26c6930c88a721aa80e8fa618696907f1574faa1cab'],
  ['entry/src/main/ets/domain/gateway/HomepageModulesGateway.ets',
   '2408b213849678c16eeb242d9a408bfda2008fefcc211c7f1821a03004daf5f1'],
  ['entry/src/main/ets/domain/model/HomepageModels.ets',
   'bc93b709f75315154f481330a2ca8a3affcd994aca97305f27daf8fd075b6ce9'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets',
   '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets',
   '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechHash.ets',
   'b783495e09bd51c72213a586acfe0ee19208ba865c65ef6df40699983518542d'],
  ['entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ets',
   '721fde669eac53529fd91b19451aab9f5473db297dec68d0254b356ea32abdf6'],
  ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets',
   '7f9680ca0603aec1c30d4a6cf345ab2af258df2622ce7640ae1943e66e2d4f1a'],
  ['entry/src/main/ets/domain/gateway/ReadAloudVoiceGateway.ets',
   'e35ee1b1f8666def96e69e50c5d2d1995eedc639a09d2aaa3b20286ea025d016'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets',
   '286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d'],
  ['entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogExporter.ets',
   '3f0d9ebafbff771987b06cc27d67e188e3ff429cf0f0f68712c96c9e5109f234'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets',
   '1c074a1610c6af3ec30e6797612a3981f893302bf84117fce3d8acc6bf4b0af7'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets',
   'f7948506c8b6288d9aeadb28ca8facec57e9bcea270d460da141671a8b6d4cec'],
];

const COPY_SET = [
  ['entry/src/main/ets/data/dao/BookmarkDao.ets', 'entry/src/main/ets/data/dao/BookmarkDao.ts'],
  ['entry/src/main/ets/data/dao/TxtTocRuleDao.ets', 'entry/src/main/ets/data/dao/TxtTocRuleDao.ts'],
  ['entry/src/main/ets/data/dao/ReplaceRuleDao.ets', 'entry/src/main/ets/data/dao/ReplaceRuleDao.ts'],
  ['entry/src/main/ets/data/dao/TagGroupRuleDao.ets', 'entry/src/main/ets/data/dao/TagGroupRuleDao.ts'],
  ['entry/src/main/ets/data/dao/DictRuleDao.ets', 'entry/src/main/ets/data/dao/DictRuleDao.ts'],
  ['entry/src/main/ets/data/dao/RuleSubDao.ets', 'entry/src/main/ets/data/dao/RuleSubDao.ts'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets', 'entry/src/main/ets/data/dao/ReadAloudVoiceDao.ts'],
  ['entry/src/main/ets/data/dao/HttpTTSDao.ets', 'entry/src/main/ets/data/dao/HttpTTSDao.ts'],
  ['entry/src/main/ets/data/entities/Bookmark.ets', 'entry/src/main/ets/data/entities/Bookmark.ts'],
  ['entry/src/main/ets/data/entities/TxtTocRule.ets', 'entry/src/main/ets/data/entities/TxtTocRule.ts'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', 'entry/src/main/ets/data/entities/ReplaceRule.ts'],
  ['entry/src/main/ets/data/entities/TagGroupRule.ets', 'entry/src/main/ets/data/entities/TagGroupRule.ts'],
  ['entry/src/main/ets/data/entities/DictRule.ets', 'entry/src/main/ets/data/entities/DictRule.ts'],
  ['entry/src/main/ets/data/entities/RuleSub.ets', 'entry/src/main/ets/data/entities/RuleSub.ts'],
  ['entry/src/main/ets/data/entities/HttpTTS.ets', 'entry/src/main/ets/data/entities/HttpTTS.ts'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets', 'entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ts'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets', 'entry/src/main/ets/data/entities/BookVoiceBindingEntity.ts'],
  ['entry/src/main/ets/data/repository/BookmarkRepository.ets', 'entry/src/main/ets/data/repository/BookmarkRepository.ts'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepository.ets', 'entry/src/main/ets/data/repository/TxtTocRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepository.ets', 'entry/src/main/ets/data/repository/ReplaceRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepository.ets', 'entry/src/main/ets/data/repository/TagGroupRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/DictRuleRepository.ets', 'entry/src/main/ets/data/repository/DictRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepository.ets', 'entry/src/main/ets/data/repository/RuleSubscriptionRepository.ts'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepository.ets', 'entry/src/main/ets/data/repository/ReadAloudVoiceRepository.ts'],
  ['entry/src/main/ets/data/repository/HttpTtsRepository.ets', 'entry/src/main/ets/data/repository/HttpTtsRepository.ts'],
  ['entry/src/main/ets/data/repository/BookmarkRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookmarkRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/TxtTocRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ReplaceRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/TagGroupRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/DictRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/DictRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RuleSubscriptionRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/HttpTtsRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HttpTtsRepositoryImpl.ts'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'entry/src/main/ets/utils/JavaRegexCompat.ts'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'entry/src/main/ets/utils/StringExtensions.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/kt/KtText.ets', 'entry/src/main/ets/utils/kt/KtText.ts'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', 'entry/src/main/ets/help/config/settings/SettingsEnums.ts'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'entry/src/main/ets/model/audio/ReadAloudTypes.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ts'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', 'entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechHash.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechHash.ts'],
  ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets', 'entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ts'],
  ['entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ets', 'entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ts'],
  ['entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogExporter.ets', 'entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogExporter.ts'],
  // ---- 第二波（BookGroup/Bookshelf/RssArticle/RssFavorite/RssReadRecord/HighlightTagRule/ChapterSpeech/HomepageModules/DatabaseMaintenance） ----
  ['entry/src/main/ets/data/BookGroupRepository.ets', 'entry/src/main/ets/data/BookGroupRepository.ts'],
  ['entry/src/main/ets/data/dao/BookGroupDao.ets', 'entry/src/main/ets/data/dao/BookGroupDao.ts'],
  ['entry/src/main/ets/data/entities/BookGroup.ets', 'entry/src/main/ets/data/entities/BookGroup.ts'],
  ['entry/src/main/ets/data/repository/BookGroupRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookGroupRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookshelfRepository.ets', 'entry/src/main/ets/data/repository/BookshelfRepository.ts'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets', 'entry/src/main/ets/data/entities/BookShelfItem.ts'],
  ['entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssArticleDao.ets', 'entry/src/main/ets/data/dao/RssArticleDao.ts'],
  ['entry/src/main/ets/data/entities/RssArticle.ets', 'entry/src/main/ets/data/entities/RssArticle.ts'],
  ['entry/src/main/ets/data/repository/RssArticleRepository.ets', 'entry/src/main/ets/data/repository/RssArticleRepository.ts'],
  ['entry/src/main/ets/data/repository/RssArticleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssArticleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssStarDao.ets', 'entry/src/main/ets/data/dao/RssStarDao.ts'],
  ['entry/src/main/ets/data/entities/RssStar.ets', 'entry/src/main/ets/data/entities/RssStar.ts'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepository.ets', 'entry/src/main/ets/data/repository/RssFavoriteRepository.ts'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssFavoriteRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssReadRecordDao.ets', 'entry/src/main/ets/data/dao/RssReadRecordDao.ts'],
  ['entry/src/main/ets/data/entities/RssReadRecord.ets', 'entry/src/main/ets/data/entities/RssReadRecord.ts'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepository.ets', 'entry/src/main/ets/data/repository/RssReadRecordRepository.ts'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssReadRecordRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/HighlightTagRuleDao.ets', 'entry/src/main/ets/data/dao/HighlightTagRuleDao.ts'],
  ['entry/src/main/ets/data/entities/HighlightTagRule.ets', 'entry/src/main/ets/data/entities/HighlightTagRule.ts'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepository.ets', 'entry/src/main/ets/data/repository/HighlightTagRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HighlightTagRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/ChapterSpeechDao.ets', 'entry/src/main/ets/data/dao/ChapterSpeechDao.ts'],
  ['entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ets', 'entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ts'],
  ['entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ets', 'entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ts'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepository.ets', 'entry/src/main/ets/data/repository/ChapterSpeechRepository.ts'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ChapterSpeechRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/HomepageModuleDao.ets', 'entry/src/main/ets/data/dao/HomepageModuleDao.ts'],
  ['entry/src/main/ets/data/dao/HomepageCustomSetDao.ets', 'entry/src/main/ets/data/dao/HomepageCustomSetDao.ts'],
  ['entry/src/main/ets/data/entities/HomepageModule.ets', 'entry/src/main/ets/data/entities/HomepageModule.ts'],
  ['entry/src/main/ets/data/entities/HomepageCustomSet.ets', 'entry/src/main/ets/data/entities/HomepageCustomSet.ts'],
  ['entry/src/main/ets/domain/model/HomepageModels.ets', 'entry/src/main/ets/domain/model/HomepageModels.ts'],
  ['entry/src/main/ets/domain/gateway/HomepageModulesGateway.ets', 'entry/src/main/ets/domain/gateway/HomepageModulesGateway.ts'],
  ['entry/src/main/ets/domain/gateway/ReadAloudVoiceGateway.ets', 'entry/src/main/ets/domain/gateway/ReadAloudVoiceGateway.ts'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepository.ets', 'entry/src/main/ets/data/repository/HomepageModulesRepository.ts'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HomepageModulesRepositoryImpl.ts'],
  ['entry/src/main/ets/domain/gateway/DatabaseMaintenanceGateway.ets', 'entry/src/main/ets/domain/gateway/DatabaseMaintenanceGateway.ts'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepository.ets', 'entry/src/main/ets/data/repository/DatabaseMaintenanceRepository.ts'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepositoryImpl.ets', 'entry/src/main/ets/data/repository/DatabaseMaintenanceRepositoryImpl.ts'],
];

/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 */
function deEnum(text) {
  return text.replace(/export enum (\w+) \{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}

/** import 后缀 .ets → .ts；无扩展名相对导入补 .ts；enum 展开 */
function toRunnable(text) {
  const swapped = text.replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const extended = swapped.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  // wave2：RSS 家族实体继承 BaseRssArticle（深链 AnalyzeRule/RssBigData 不进树）→ 指向 case 替身；
  // @kit.ArkTS（Charsets）→ kit 空壳替身。两者均 README「证据边界」登记。
  const stubbed = extended
    .replace(/(from\s+)(['"])[^'"]*BaseRssArticle\.ts\2/g, (m, pre, q) => pre + q + '../../stubs/BaseRssArticleStub.ts' + q)
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, (m, pre, q) => pre + q + '../../stubs/KitArkTs.ts' + q);
  return deEnum(stubbed);
}

function fail(message) {
  process.stderr.write('prepare(repoimpl-wave1): ' + message + '\n');
  process.exit(2);
}

// 产品依赖钉断言：调用方只给数据（产品路径 / 钉值），判据在共享模块里只有一份。
assertProductPins({ selfRoot: REPO, caseDir: join(HERE, '..'), pins: PRODUCT_PINS, fail });

// 第一遍：读源 + 收集全部 export interface 名（strip-types 擦接口 → import 它们必须写 import type）
const rendered = new Map();
const ifaceNames = new Set();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  rendered.set(dst, toRunnable(readFileSync(from, 'utf8')));
  for (const m of rendered.get(dst).matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
// 第二遍：拆 import——绑定名落在接口集里的移进 import type
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
  const types = names.filter((n) => ifaceNames.has(n));
  const values = names.filter((n) => !ifaceNames.has(n));
  const parts = [];
  if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
  if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
  return parts.join('\n');
});

rmSync(join(HERE, '..', '.tmp'), { recursive: true, force: true });
for (const [, dst] of COPY_SET) {
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, splitImports(rendered.get(dst)));
}
// 替身：AppDatabase.withTransaction（顺序语义；真身的嵌套去重/回滚不在本 case 证明内，见 README 证据边界）
mkdirSync(join(TREE, 'entry/src/main/ets/data'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/data/AppDatabase.ts'),
  'export class AppDatabase {\n' +
  '  static executedSql: string[] = [];\n' +
  '  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> { return await fn(); }\n' +
  '  static getStore(): { executeSql: (sql: string) => Promise<void> } {\n' +
  '    return { executeSql: async (sql: string) => { AppDatabase.executedSql.push(sql); } };\n' +
  '  }\n' +
  '}\n');
  mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
  writeFileSync(join(TREE, 'entry/src/main/ets/stubs/BaseRssArticleStub.ts'),
    '// case 替身：BaseRssArticle 深链（AnalyzeRule/RssBigData）不进本 case 树；字段 origin/link/variable 与真身同名；\n' +
    '// variableMap 懒解析语义不在本 case 证明内（README 证据边界）。\n' +
    'export class BaseRssArticle { origin: string = \'\'; link: string = \'\'; variable: string | null = null; }\n');
  writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'),
    '// case 替身：@kit.ArkTS 空壳（Charsets 的 util.TextDecoder 不在本 case 断言路径）。\n' +
    'export const util: Record<string, Object> = {};\n');
  // toRunnable 对 @kit.ArkTS 统一改写成 '../../stubs/KitArkTs.ts'：ets/utils/* 相对落到 entry/src/main/stubs。
  mkdirSync(join(TREE, 'entry/src/main/stubs'), { recursive: true });
  writeFileSync(join(TREE, 'entry/src/main/stubs/KitArkTs.ts'),
    '// case 替身：@kit.ArkTS 空壳（同上；供 ets/utils/Charsets.ts 的 ../../stubs 解析）。\n' +
    'export const util: Record<string, Object> = {};\n');
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
