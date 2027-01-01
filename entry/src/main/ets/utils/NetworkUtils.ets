/**
 * 上游 utils/NetworkUtils.kt（303 行）1:1 落地：联网判定 / URL 编码判定 / 绝对地址 / 域名与 IP 工具。
 *
 * 收口（§5.1 替换即删除，2027-01-02 issue #686）：
 *  - 原 service/source/BookSourceUtils.ets 的 getBaseUrl/getSubDomain/getSubDomainOrNull/isIPv4Address/
 *    isIPv6Address/isIPAddress + okhttp PublicSuffixDatabase 复刻（PSL 表 8318 规则 / 8 例外）整体迁入本文件，
 *    旧文件删除、调用方改引本文件；
 *  - 原 service/source/engine/Utils.ets 的 getAbsoluteURL/resolveUrl/normalizePath 删除，调用方改引本文件；
 *  - 详细平台边界（PSL 表来源 / punycode / parseUrlHost）沿用迁移前 BookSourceUtils.ets 文件头说明：
 *    1) ArkTS 没有 java.net.URL，parseUrlHost()/parseBaseUrl() 按 Java URL 的 authority 解析规则用字符串实现；
 *    2) java.net.IDN.toUnicode 只用于把 punycode 标签解码后再与 PSL 规则比对（RFC 3492 解码，无 Nameprep）；
 *    3) PSL 数据表内嵌（okhttp 5.1.0 PublicSuffixDatabase.list；规则 8318 条 / 例外 8 条，只保留会改变 eTLD+1 的规则）；
 *    4) 空标签域名（"a..b"）显式抛错走 runCatching 回退分支（与上游 okhttp 越界被吞同口径）。
 *
 * B 档平台替身（登记见 docs/known-deviations.md）：
 *  - android.net.ConnectivityManager / NetworkCapabilities（isAvailable）→ HarmonyOS @kit.NetworkKit：
 *    connection.getDefaultNetSync() + connection.getNetCapabilitiesSync()；netId===0 视作无活动网络；
 *    BearerType WIFI/CELLULAR/ETHERNET/VPN 对应上游 TRANSPORT_WIFI/CELLULAR/ETHERNET/VPN
 *    （BLUETOOTH 不视为可用）。
 *  - getLocalIPAddress(): List<InetAddress> → string[]（默认网络网卡的 IPv4 非回环地址）；
 *    取不到或异常时返回空表（上游 SocketException 分支 printOnDebug 后返回 emptyList）。
 *  - java.net.URL(base, rel) 相对解析 → 本文件 parseBaseUrl/resolveRelative（RFC 3986 子集：绝对/协议相对/
 *    绝对路径/相对路径/.././query/fragment；不做 IDN 与非法字符规范化）。
 *  - e.printOnDebug() → 静默（调试打印非业务语义）；AppLog.put → utils/AppLog.ets#Logger.info。
 */
import { connection } from '@kit.NetworkKit';
import { isAbsUrl, isDataUrl } from './StringExtensions';
import { ktTrim } from './kt/KtText';
import { Logger } from './AppLog';

/** PSL 规则表（按反序字符串排序的前向编码；每行第 1 个字符是公共前缀长度 + 0x30） */
const PSL_RULES_TABLE: string = '0ab.gro\n3lim\n3moc\n3sr\n3ten\n4opsgolb\n3ude\n3vog\n1c.ba\n4m\n4n\n3cb\n4g\n4q\n3ep\n3fn\n3ks\n4y\n3ln\n3no\n3oc\n3pi-on\n4ohsdaerpsym\n3sn\n3tn\n4opsgolb\n3un\n3vedwa.*\n3xob\n3ysrab\n1idem.remarf\n2sa.nomead\n5snduolc\n5xid\n1kdov.aaa\n1l.gro\n3moc\n3ofni\n3rep\n4nb\n3ten\n4ni\n3ude\n3vog\n1m.ca\n3gro\n3oc\n3sserp\n3ten\n3vog\n1n.gro\n3moc\n3oc\n3ten\n4la\n3vog\n1p.bog\n3ca\n3dem\n4ls\n3gni\n4ro\n3moc\n5n\n3oba\n3ten\n3ude\n2ra.461e\n56pi\n5emoh\n5iru\n5nru\n5rdda-ni\n5siri\n1q.eman\n3gro\n3hcs\n3lim\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n1s.bup\n3dem\n3gro\n3hcs\n3moc\n3ten\n3ude\n3vog\n2ac.uban.iu\n1u.acinniv\n4emirc\n4ihzhziropaz\n5stynniv\n5ttaprakaz\n4sedo\n5sedo\n4tlay\n4vatlop\n3bs\n3cc\n3dargovorik\n4o\n5roghzu\n7hhzu\n4tl\n3ehzhziropaz\n4i\n4nvir\n4t\n3fi\n4ni\n3gl\n4ro\n3hk\n3istvinrehc\n4ykstynlemhk\n:vypork\n3kc\n4m\n4snagul\n7hul\n5tenod\n6ul\n5viknarf-onavi\n6orteporpend\n>ind\n3liponret\n4opotsabes\n:ves\n4p\n3mk\n4oc\n4s\n4yrk\n3nc\n4d\n4i\n4osrehk\n4v\n4ylov\n3oc\n4nvor\n3pd\n4p\n4z\n3rc\n4imotihz\n4k\n4ymotyhz\n3sk\n3ten\n4l\n4z\n3ude\n3v\n4c\n4ealokin\n5ik\n4ialokym\n5hinrehc\n5krahk\n5vl\n5yk\n4k\n4l\n4og\n6inrehc\n5krahk\n4r\n3xc\n3yikstinlemhk\n4mus\n4sakrehc\n5sakrehc\n5tvonrehc\n3zib\n4u\n1z.bew\n3ca\n4in\n5rga\n3gro\n3lim\n4oohcs\n3mon\n4t\n3oc\n5.topsgolb\n4gn\n3radnorg\n3sin\n3ten\n4la\n3ude\n3vog\n3wal\n2zip.korgn\n0bb.erots\n3gro\n3moc\n3oc\n4fni\n3ten\n3ude\n3vog\n4t\n3zib\n1l.gro\n3moc\n3ten\n3ude\n3vog\n1s.gro\n3moc\n3ten\n3ude\n3vog\n1ulc.elej\n5snduolc\n5ysrab\n2p.di.*\n4nik.*\n4ysrab\n0ca.gro\n3kcabdeef\n3lim\n3moc\n3rrd\n3smrof\n3ten\n3ude\n3vog\n1c.eugaelysatnaf\n3gnipparcs\n3liamwt\n3nwaps.secnatsni\n3revres-emag\n3snduolc\n4otohpym\n4pparevelc\n4seccaptf\n3xsc\n1e.21k\n3bog\n3dem\n3esab\n3gro\n3laiciffo\n4im\n3moc\n3nif\n3ofni\n4rp\n3ten\n3ude\n3vog\n1l.gro\n3moc\n3oc\n3ten\n3ude\n3vog\n3yo\n1m.mt\n3ossa\n1n.mon\n3ossa\n1s.gro\n3moc\n3ten\n3ude\n3vog\n1v.e0\n3gro\n3lim\n3moc\n3sndym\n3ten\n3ude\n3vg\n5.d\n4og\n0db.*\n1c.vog\n1g.ude\n3vog\n1i.ased\n3bew\n3ca\n3hcs\n3lim\n3oc\n5.topsgolb\n4g\n3ro\n3sepnop\n3ten\n3ym\n5.ssr\n3zib\n1liub.0v\n1m.ri\n3topsgolb\n1rk.oc\n4ude\n1s.dem\n3gro\n3moc\n3ofni\n3ten\n3ude\n3vog\n4t\n1t.topsgolb\n1uolc.abura-vnej.1ti\nAabura.rue.1ti\n7tcepsrep\n7xo\n9.ku\n:nt\n6baltam\n7dnevar\n7ewilek\n=.sc\n6citsalej.piv\n6drayknil\n6elej\n7tisotnegam.*\n6gnitsohdnert.ed\nChc\n6letemirp\n>.ku\n6medaid\n7ialcer.ac\n>ku\n>su\n6nevueluk\n7woru\n6paz\n6qhelbavresbo\n6rehcnar-no.*\n8polroov\n7opav\n8tnemele\n6scitats.*\n7ecivres-nosinu\n6tenraxa.1-se\n7ikcatsno.snur\n7lobevres\n6ululetoj\n6wcs.gnilebaltrams\n:koobelacs\n:latemerab.1-rap-rf\nFsma-ln\nD2-rap-rf\n:rap-rf.3s\nAcnf\nD.snoitcnuf\nAetisbew-3s\nAmhw\nAs8k\nD.sedon\nAtipkcoc\n:s8k\n;ecnatsni.bup\nDvirp\n;ma-ln.3s\nAetisbew-3s\nAmhw\nAs8k\nD.sedon\nAtipkcoc\n:waw-lp.3s\nAetisbew-3s\nAs8k\nD.sedon\nAtipkcoc\n6xelpciffart\n6yawocne.ue\n0ea.ca\n3gro\n3hcs\n3lim\n3oc\n3ten\n4opsgolb\n3vog\n1b.ca\n3etisbew321\n3gnitsohbew\n3lrusnart.*\n3nevueluk.yxorpze\n3pohsdaerpsym\n3snduolc\n5oitulostsohretni.duolc\n3topsgolb\n1calp.oc\n3ps.fh\n8.citats\n6lla4sx\n6rebu\n6sonoi-ppa\n6tcejorp\n7safym\n6uyieh\n1d.1sndnyd\n342pi-nyd\n37erauqs\n3amil4\n3brb-ni\n3decalpb\n3ecapsrebu.*\n4daregtmueart\n4luhcsvresi\n4mohsnd\n4nihcamyek\n4tiesbew321\n3gifnocecapsbew\n3hcierebsnoissuksid\n3keegnietsi\n3lsd-ni\n3moc\n4rofttalpluhcs\n3n-i-g-o-l\n4aw-ym\n4elletsebgitsnüg\n5sgnutiel\n4iemtsi\n5lreb-ni\n;yd\n4norblieh-sh.ti.hcraeser-segap\nCsegap\n4oitatsksid-ygolonys\n4pv-ni\n8yd\n6nyd\n4refeilgitsnüg\n3orp-ytinummoc\n3ph21\n4iog\n7ol\n4ohsdaerpsym\n3rentrapdeeps.remotsuc\n5su-lautriv\n7lautriv\n5tadpusnd\n6tub-ni\n6uor-ym\n5vres-ebucl\n;mohym\n9bew-emoh\nA.nyd\n9luhcs\n4ogiv-niem\n9ym\n3sd-onys\n6ygolonys\n4nd-dd\n7nufiat\n7sehcsimanyd\n7tenretni\n7yard\n6isoc.nyd\n6ps\n6yard\n4oper-nvs\n9tig\n4sndd\n8.nyd\n9sndnyd\n3topsgolb\n3vresi-niem\n9tset\n3xi2\n3yawetag-llawerif\n;ym\n4ksurf.*\n4srab\n4tic-amil\n3ztenmitbel\n7sadtretteuf\n1e.bil\n3dem\n3eif\n3gro\n3irp\n3kiir\n3moc\n6.topsgolb\n3pia\n3ude\n3vog\n1g.gro\n3loohcs\n3moc\n3ten\n4vp\n3ude\n3vog\n2ap.3xlh\n5detalsnart\n5grebedoc\n5kselp\n5mea\n5sndp\n5wolfyeh\n5xlh\n5ycvrp\n6kcor\n2naro.hcet\n1i.pohsdaerpsym\n3topsgolb\n3vog\n1j.fo\n3gro\n3oc\n3ten\n1k.ca\n4s\n3em\n4n\n3ibom\n3oc\n5.topsgolb\n4fni\n4g\n3ro\n1m.432i\n4pct\n5v\n366c\n3ailisarb\n3ca\n3duolcsd\n3epcm\n3gro\n4s-raegelif\n3hctilg\n3kcatsegde\n3noitatsksid\n3obmoy\n4c\n4tnigol\n5poh\n3pion\n5snart.etis\n4ohbew\n3raegelif\n4idcm\n4ofsnd\n3sdym\n4ndd\n4ti\n4umhol\n3ten\n4farc\n4sacdnuos\n5ohon\n3ude\n3virp\n4og\n3ygolonys\n4srab\n2an.reh.togrof\n5sih.togrof\n1nilno.egats-oree\n7oree\n7redliubetisbew\n7ysrab\n2o.ecivres\n4nik.*\n3z.66duolc\n5amil\n5notirt.*\n5tikcats\n1p.bog\n3gro\n3lim\n3moc\n5n\n3ten\n4opsgolb\n3ude\n1r.moc\n3nac\n3ossa\n3topsgolb\n2ots.erawpohs\n7saberots\n6yflles\n7srab\n1s.a\n4disnim321\n3b\n4ibnal\n4rofmok\n3c\n4a\n3d\n4b\n4narb\n5ubroflanummok\n3e\n3f\n4noc\n3g\n4ro\n3h\n4f\n3i\n4trap\n3k\n4shf\n3l\n3m\n4oc\n4t\n3n\n4mygskurbrutan\n3o\n3p\n4ohsdaerpsym\n4p\n3r\n4owebdluocti\n3s\n4serp\n4yspoi\n3t\n4opsgolb\n3u\n3vhf\n3w\n3x\n4uvmok\n3y\n3z\n1tatse.etupmoc.*\n2is.areduolc.*\n6vnac.ym.*\n5bewwuoj\n5derauqspw\n5elej\n6nilnigol\n6rocevon\n6winmo\n5hsmroftalp.*\n5krowtenoilof\n6wnf\n5laicosnepo\n5neyb\n6oiton\n7yc\n5sihtedam\n6pvtsaf\n5thrs\n6st.*\n5wolfyeh\n5xevnoc\n6ulel\n5ysrab\n4bew.remarf\n1v.21e\n3bew\n4ib\n4og\n3cer\n5t\n3erots\n3gro\n3lim\n3moc\n5n\n4rif\n3oc\n4fni\n3rar\n3stra\n3ten\n4ni\n3ude\n3vog\n2il.mea\n5pwe.*\n5xlh\n1y.gro\n3lim\n3moc\n3ten\n3ude\n3vog\n0fa.gro\n3moc\n3ten\n3ude\n3vog\n1b.vog\n1c.topsgolb\n1n.bew\n3cer\n3erots\n3moc\n4rif\n3ofni\n3rehto\n5p\n3stra\n3ten\n1p.gro\n3moc\n3ude\n1t.hcs\n1w.hcs\n3zib\n0ga.gro\n3moc\n5n\n3oc\n3ten\n1b.0\n31\n32\n33\n34\n35\n36\n37\n38\n39\n3a\n3b\n3c\n3d\n3e\n3f\n3g\n3h\n3i\n3j\n3k\n3l\n3m\n3n\n3o\n3p\n3q\n3r\n3s\n3t\n4opsgolb\n3u\n3v\n3w\n3x\n3y\n4srab\n3z\n1e.eman\n3gro\n3ics\n3lim\n3moc\n6.topsgolb\n3nue\n3ten\n3ude\n3vog\n1g.gro\n3lenap\n8.nomead\n3oc\n3saak\n3ten\n4ikcats\n1k.gro\n3lim\n3moc\n3su\n3ten\n3ude\n3vog\n1m.drp\n3gro\n3lim\n3moc\n5n\n3oc\n3ude\n3vog\n1n.clp\n3dtl\n3eman\n3gro\n3hcs\n3i\n4bom\n3lim\n4oc\n3moc\n6.topsgolb\n4rif\n3neg\n3ogn\n3ten\n3ude\n3vog\n3zib\n6.gl\n7ld\n7no\n7oc\n8g\n2itsoh.tfarcnepo\n2o.lbo\n1oog.duolc\n5etalsnart\n5tnetnocresu.*\n1p.*\n1ro.77ndc.c\n;sr\n4aremacytirucesym\n5tneimip\n6sivretla\n5z\n4bew-llams\n4cimanyd-pi\n4dab-yrev-si\n5esufnocsim\n6vas-si\n5nuof-si\n5oog-yrev-si\n5uolcarfniarodef\n9ehtgnituor\n9mw\n4ea\n5cin-yrev-si\n5grofloot\n9peh\n5las-4-ffuts\n6poeparodef\n5m-morf\n6agevres\n6ohruoyslles\n5nozdop\n5rehwongniogyldlob\n6iwym\n6uces-77ndc.nigiro.lss\n5tadidnac-a-si\n6is-ybboh\n8golb\n4fehc-a-si\n4golbymdaer\n4keeg-a-si\n:si\n5h\n5nut\n4lacol-si\n5iamwt\n6ve-yrev-si\n5lawerif-ym\n<ym\n5sd-ni\n4macssecca\n5edom-elbac\n4nafblm\n7cfu\n7egelloc\n7lfn\n7scitlec-a-si\n8niurb-a-si\n8tap-a-si\n7xos-a-si\n5ibptth\n5oitatsksid\n6rviop\n5pj\n6v-ni\n4ojodsnd\n5tpaz\n7oh\n4pi-on\n6fles\n5ohbew\n6tksedeerf\n5tfemoh\n8vres\n7ym\n4regatop\n6ppepteews\n6su-xunil-a-si\n5vdmac\n4sailanyd\n9snd\n6nymsd\n5balfmw\n6bevres\n5dikcet.3s\n6ylimaf\n5eirfotatophcuoc\n5j\n5koob-daer\n5ltbup\n5nd-won\n7deerf\n7emoh\n7golb\n7kcud\n7mood\n7nyd\n:.emoh\n;og\n7ps\n7rvd\n7tog\n7uolc\n5sa-skcik\n6ndd\n5tnemhcattaomb\n5u\n4tcejorparodef.duolc\nBgts.so.ppa\nBso.ppa\n7riderbew\n5eews-yrev-si\n6nretniehtfodne\n<fodne\n5hgink-a-si\n5sixetnod\n;seod\n6oh-emag\n7l-si\n6rifyam\n4ue\n6.ac\n7dc\n7eb\n8d\n8e\n8i\n8m\n8s\n7gb\n8n\n7hc\n7if\n8s\n7kd\n8m\n8s\n8u\n7la\n8i\n8n\n8p\n7nc\n8i\n7on\n8r\n8ssa\n7pj\n7rf\n8g\n8h\n8k\n8t\n7se\n8i\n8u\n7ta\n8en\n8i\n8l\n8m\n8ni\n8p\n7ua\n8de\n8h\n8l\n8r\n7vl\n7yc\n8m\n7zc\n8n\n4vresnyd\n4xinuemoh\n5unilemoh\n4ylimafxut\n5raidanetah\n5srab\n1s.delacsne\n3gro\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n1u.ca\n4s\n3en\n3gro\n3moc\n3oc\n4g\n3ro\n3topsgolb\n0hb.gro\n3moc\n3ten\n3ude\n3vog\n1c.7erauqs\n3amil4\n3duolc-drayknil\n3elacsduolc.amr.stcejbo\n>gpl.stcejbo\n>tsuc\n4tisbew321\n3gniksnd\n3ph21\n4ohsdaerpsym\n3sndtog\n6uolc\n3tenerif.*\n;cvs.*\n4opsgolb\n3wolf.ea.1pla\n9nigneppa\n3xi2\n3ytic-amil\n2et.spparevelc\n1g.gro\n3lim\n3moc\n3ude\n3vog\n1k.*\n1p.gro\n3i\n3lim\n3moc\n3ogn\n3snduolc\n3ten\n3ude\n3vog\n1s.gnabhsah\n4ro\n3lim\n3moc\n4roftalp.su\n<tne\n<ue\n3ten\n3vog\n3won\n1t.ca\n3enilno\n3im\n3ni\n3oc\n4g\n3pohs\n3ro\n3ten\n2laeh.arh\n1vo.lopdren\n0ia.ffo\n3gro\n3moc\n3remarf\n3ten\n3uwu\n1b.gro\n3moc\n3oc\n3ro\n3ude\n2om.duolcsd\n5ysrab\n1c.ca\n3de\n3gro\n3moc\n3nif\n3oc\n4g\n4ssa\n3ro\n3ten\n4ni\n4roporéa\n3ude\n3vuog\n1f.dnala\n3iki\n4spak\n3mroftalpduolc.if\n3nenikkäh\n3pohsdaerpsym\n3retnecatad.omed\n>saap\n3topsgolb\n3uvisitok321\n3yd\n1g.dom\n4tl\n3gro\n3moc\n3ude\n3vog\n1k.gro\n3moc\n3ofni\n3ten\n3ude\n3vog\n3zib\n2iw.remarf\n1l.aac\n3topsgolb\n1n.bew\n4og\n3ca\n3gro\n3lim\n3moc\n5n\n3ni\n3oc\n4fni\n3ten\n4ni\n3ude\n3zib\n1s.5f\n3egaptig\n3ppatig\n3topsgolb\n1v.21k\n3gro\n3moc\n3oc\n3ten\n0jb.acirfa\n3eto\n3gro\n3moc\n4siruot\n3oc\n5e\n4fni\n4noce\n4rga\n4tser\n3russa\n3setcetihcra\n4risiol\n4tacova\n3ten\n4naruatser\n4opsgolb\n3ude\n3vinu\n3yenom\n1f.ca\n3eman\n3gro\n3lim\n3moc\n3ofni\n4rp\n3ten\n3vog\n3zib\n1t.bew\n3ca\n4in\n3eman\n3gro\n3lim\n3moc\n3oc\n4g\n3ten\n4ni\n4set\n3ude\n3vog\n3zib\n0kc.*\n1d.edisemmejh321\n4rots\n3ger\n3mrif\n3oc\n3pohsdaerpsym\n3topsgolb\n3zib\n1f.*\n1h.cni\n3dtl\n3gro\n3moc\n3saaces\n3ten\n4opsgolb\n3ude\n3vdi\n4og\n3人个\n4個\n4箇\n3司公\n3府政\n3絡網\n4网\n3織組\n4组\n3织組\n4组\n3络網\n4网\n3育敎\n4教\n1l.bew\n3ca\n4os\n3dtl\n3gro\n3hcs\n3letoh\n3moc\n3nssa\n3ogn\n3prg\n3ten\n4ni\n3ude\n3vog\n1m.eman\n3fni\n3gro\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n1nil.bewd.*\n5egarotstfn.sfpi\n5noyc\n5pepym\n5ztirfym\n1p.bew\n4og\n3ca\n3gog\n4ro\n3kog\n3maf\n4oc\n3nog\n3pkg\n4og\n3sog\n3ten\n3ude\n3vog\n3zib\n1rowten.htumiza\n8nolt\n8oc\n9vra\n8secla.*\n1s.topsgolb\n1u.ca\n4lp\n3dtl\n3ecilop\n4m\n4tismin\n3gro\n6.gul\n:g\n7sgul\n7yrettolylkeew\n?tiniffa\n9tneelffar\n3hcs.*\n3lenap-tnednepedni\n3nnoc\n4oissimmoc-layor\n>tnednepedni\n3oc\n5.bunsorter.tsuc\n6enilnoysrab\n6krametyb.hd\n?mv\n6omida\n6pi-on\n7ohsdaerpsym\n6tfihsreyal.j\n7opsgolb\n6vres-hn\n6ysrab\n4rpoc\n3psoh\n3shn\n4ppaduolcvogelcaro.*\n3ten\n4nmyp\n4seuqni-tnednepedni\n3vog\n6.ecivres\n7ipa\n7ngiapmac\n3weiver-tnednepedni\n3yriuqni-cilbup\n;tnednepedni\n4srab\n0la.gro\n3lim\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n2icnanif.oc\n2tigid.sppaduolc\nA.nodnol\n1c.bog\n3lim\n3oc\n3snduolc\n3topsgolb\n3vog\n1g.gro\n3moc\n3oc\n3ten\n3ude\n3zib\n1i.21k\n3ca\n3fdi\n3gro\n3inum\n3oc\n5.egapvar\n6redrotibat\n6tibatym\n7opsgolb\n3ten\n3vog\n2ame.kwat.p\n6otkwat.p\n6psirc.no\n1labteksab.sua\n;zn\n1m.esserp\n3gro\n3moc\n3ten\n3ude\n3vog\n4uog\n1n.etisbew321\n3lrusnart.*\n3nomed\n5rtsic\n3oc\n3pohsdaerpsym\n3retsulc-gnitsoh\n3topsgolb\n3vog\n3yalphk\n1ol.gmo\n2oc.ed\n5rotnemele\n1p.2uoy\n3acindiws\n7gel\n4dg\n5ortso\n5urawon\n4idem\n5mraw\n5nydg\n4keloguld\n8rtso\n5slopolam\n5tsu\n5ytsyrut\n4lip\n5okzs\n6w-awolats\n7oksnok\n4mrifd\n4nerapohs\n5img\n5zcel\n4rog-aibab\n:nelej\n7j\n7z\n4syn\n4tsaim\n4waleib\n7i\n7o\n6zsraw\n5onamil\n6tainop\n4zeiwolaib\n5mol\n3ceiwalselob\n7onsos\n8rtso\n5leim\n7zrogz\n4orw\n4p\n3dem\n4ia\n4ragrats\n4uolcinu\n8sds\n3ecilrog\n6naibap\n6weinreiks\n7ilg\n7ohcarats\n:orp\n8klop\n8tak\n5yzreibok\n4icsjuoniws\n5ksromop\n5saldop\n4lahdop\n5opo\n4napokaz\n4tatselaer\n5iselpmis\n4zromop\n5swozam\n3galble\n4ezrbolok\n9nrat\n4ro\n3hcyzrblaw\n3icsomohcurein\n4grat\n4klawus\n3kcolp\n4erut\n5walcolw\n4inbyr\n6diws\n6sark\n4le\n4onas\n5tsylaib\n4robel\n7lam\n4sals\n5jazel\n5nadg\n5puls\n5rowezrp\n3lcolw\n4er\n5vart\n4iam\n5m\n3moc\n5dar\n5n\n5tyb\n4sg\n5iruot\n4t\n5a\n3nagaz\n5nzop\n4ibul\n5cezczs\n5lbul\n5molow\n5nok\n5zdeb\n7obeiws\n4uleiw\n5rot\n4ytzslo\n5zrtek\n6seic\n3oc\n4fni\n4kcelo\n5sleib\n5zdolk\n4lkan\n4nleim\n5pek\n5tuk\n6yzczs\n5zcopo\n6eing\n6rowaj\n4rga\n4tnokd\n5ua\n4wejarg\n5ogarm\n3peeb\n5lks\n8emoh\n4klwwortso\n4ohs\n7-ecremmoce\n7daerpsym\n3romophcaz\n3sklofc\n4os\n3taiwop\n4en\n4opos\n4ra\n4sezc\n3ude\n3virp\n4og\n6.aio\n8p\n8s\n9w\n7bnip\n:w\n7ci\n7dtiw\n7eko\n8ssp\n:w\n7fiw\n7gimu\n8u\n7hiiw\n7migu\n8rio\n8u\n9o\n7nds\n:ipz\n7oks\n8p\n9pu\n8s\n8wtsorats\n7pa\n8sp\n:mk\n:pk\n:wk\n8um\n9p\n8wk\n8z\n7rhcso\n8ksw\n8p\n8s\n7si\n8oiw\n8u\n8zu\n7talusnok\n7wgzr\n8ip\n9rg\n9w\n8m\n8oo\n9pu\n8u\n9imzw\n7zkw\n8ouw\n3walcorw\n6sizdow\n5w\n4ogolg\n5kark\n6ul\n6zsurp\n5raz\n6gew\n5trabul\n6sugua\n5zcoks\n6sezr\n3xes\n3ybuzsak\n4dazczseib\n5ikseb\n4hcyt\n4njes\n5lod-zreimizak\n4pal\n4rogt\n5uzam\n4walup\n4zutrak\n3zam-awar\n4caprak\n5iwol\n5zsogdyb\n4dalezc\n6reis\n5ol\n4ib\n4reigz\n4silak\n6p\n5uklo\n1s.gro\n3moc\n3ten\n3ude\n3vog\n1t.vog\n0ma.enummoc\n3gro\n3moc\n3oc\n4idar\n3ten\n4opsgolb\n2et.citsalej\n5esruocsid\n1b.gro\n3moc\n3ten\n3ude\n3vog\n1c.moc\n3oc\n3ten\n3vog\n1d.gro\n3moc\n3oc\n3ten\n3ude\n3vog\n1f.gro\n3moc\n3oidar\n3resu.*\n3ten\n3ude\n1i.ca\n3gro\n3moc\n3oc\n5.clp\n6dtl\n3ten\n4t\n3vt\n1j.*\n1k.drp\n3erianiretev\n4sserp\n3gro\n3lim\n3moc\n5n\n4t\n3nicedem\n3ossa\n3pooc\n3seriaton\n4neicamrahp\n4sa\n3ude\n3vog\n4uog\n1m.*\n1o.dem\n3gro\n3moc\n4uesum\n3oc\n4rp\n3ten\n3ude\n3vog\n2c.0x\n4121sesaila\n5dna1-sppa\n42aq\n43pmevres\n4ac-morf\n6irbafno\n8fa\n5g-morf\n6oy-sehcaet\n5i-morf\n5m-morf\n6all-a-si\n9amai\n5p-morf\n6c-a-si\n5remacytirucesym\n5s\n5tadtsudgniht\n6emta\n5v-morf\n5w-morf\n5z\n4bew-sndnyd\n7arukas\n7draiw.segap\n7ottad\n5ildts.ipa\n4camytirucesemoh\n5d-morf\n5esyrcs\n5itsalej.omed\n5n-morf\n6vym\n5pkroweht\n6ytirucesemoh\n5rievres\n5s-morf\n4daerotffuts\n5ecalpb\n6ifitrec-si\n>ton-si\n6rewopenignepw\nC.sj\n6tsoh-scodehtdaer\n:2a\n:ecapsppa\n5i-morf\n6parpc\n6rgevissam.saap\n5m-morf\n5n-morf\n6abeht-htiw-si\n5orpnonduolcwm\n5s-morf\n5uolc-noitatsyalp\n:revelc.secivres.*\n9ehtgnituor\n9hr\n9iafaw.dej\n@yr\n9meaeboda\nA.ved.*\n9nevia\n9panqym\n?-ahpla\n@ved\n9sanym\n:metsystuo\n9vedj\n<pw\n5vreser\n5wetomer\n4ebutuoyhtiw\n5capsylop\n6iffo-sndnyd\n6rofselas.mroftalp.gts-redliub-edoc.tset.100.*\n5d\n6-morf\n6oc.redliub-gts.*\nAved.*\n@.*\n8elgoog\n7nil.recnalabedon.*\n;srebmem\n8neve.1-su\n?ue\n=2-su\n?ue\n=3-su\n?ue\n=4-su\n?ue\n5erf-sndnyd\n8sndd\n5filflahevres\n5garots-77ndc\n6de-yltsaf\n6nahcxeevres\n5ihcet-a-si\n6p-sekil\n5kauqevres\n6irtsretnuocevres\n5lbitpa-no\n6googhtiw\n5magevres\n6ina-otni-si\n6oh-sndnyd\n9ta-sndnyd\n5n-morf\n6ilno-evreser\n:ysrab\n6og-si\n5pacsledom\n5ralfduolcyrt\n6ehwynanohtyp\nB.ue\n6ihcec\n5srun-a-si\n5tinuarepo\n7s-ybboh\n8aloy\n8bew-evil\n8elpmis\n8rodabew\n8tipohs\n8xiw\n6omer-sndnyd\n6ysgolb\n5vals-elcibuc-a-si\n6itavresnoc-a-si\n5zamkcar\n6eelg\n6iig\n4fehc-a-si\n4gnigats-raeghtua\n<swennwot\n7ksndd\n7robsikrow\n7tsoh-bt.etis\n5ofgp\n6lb-sndnyd\n8anetah\n8sihtsetirw\n4hn-morf\n5o-morf\n4ico-remotsuc.*\nAico.*\nApco.*\nAsco.*\n5fiwehtno\n5h-morf\n5kiw-sndnyd\n5m-morf\n5paerocne\n6detsoh\n5r-morf\n5w-morf\n5zihcppa\n6nilppa\n4jn-morf\n4ka-morf\n6erfocsic\n5cils-si\n5eeg-a-si\n:si\n8sndd\n5h\n5latsnaebcitsale\nD.1-htron-ue\nIuos-em\nMfa\nMpa\nMue\nGlartnec-ac\nOli\nOue\nGtsae-as\nLpa\nLsu\nLvog-su\nKhtron-pa\nMuos-pa\nIew-su\nLue\nLvog-su\nE2-tsae-su\nKhtron-pa\nMuos-pa\nIew-su\nLue\nE3-tsaehtron-pa\nMuos-pa\nIew-ue\n5nil-kaerts\n5o-morf\n5radhtiwtliub\n6ow-sndnyd\n9ta-sndnyd\n8ten-orehkcats\n5sedal\n5u\n4la-morf\n6colottad\n6rebil-a-si\n5f-morf\n5i-morf\n6am-sndnyd\n8detsohpw\n5lecelffaw\n5rihwyap.*\n6u-elpmis\n8taen\n5ssukoreh\n5xegap\n4mme0.*\n5n-morf\n5rofepyt.orp\n9rerac-htlaeh\n5sacrasevres\n5uirarret-yltsaf\n4nacilbuper-a-si\n6f-sllub-a-si\n7racsan-a-si\n6icisum-a-si\n7ratrebil-a-si\n6tarukas\n5c\n5dchsums\n7umpw\n5eerg-a-si\n5i-morf\n6jod\n5m-morf\n5oehtnaptog\n6isam-al-a-tse\n6rtap-el-tse\n6siam-al-a-tse\n7replausunu\n5pj\n5t-morf\n4obordym\n5c\n5hce-namtsop\n5idutsxiw\n5jodsnd\n5m-morf\n6ed-baltlow\n5niloxip\n5tingocnozama.1-htron-ue.htua\nFuos-em.htua\nJfa.htua\nJpa.htua\nJue.htua\nDlartnec-ac.htua\nLem.htua\nLli.htua\nLue.htua\nDtsae-as.htua\nIpa.htua\nIsu.htua\nLspif-htua\nHhtron-pa.htua\nJuos-pa.htua\nFew-ac.htua\nIsu.htua\nLspif-htua\nIue.htua\nIvog-su.spif-htua\nB2-htuos-pa.htua\nJue.htua\nDlartnec-ue.htua\nDtsae-su.htua\nLspif-htua\nHhtron-pa.htua\nJuos-pa.htua\nFew-su.htua\nLspif-htua\nIue.htua\nB3-tsaehtron-pa.htua\nJuos-pa.htua\nFew-ue.htua\nB4-tsaehtuos-pa.htua\n6tadym\n4p2pevres\n5aelutym\n5i-sndnyd\n6fles\n6ogol\n6ruoyesol\n:hctid\n6ymeerf\n8teg\n5ohsdaerpsym\n5pa-rettalp\n7anis\n;piv\n7esaberif\n7iparts\n=.aidem\n7k1\n7nuspu\n7oifilauq\n7raegyks\n8oetem\n=.ue\n7tilmaerts\n7ukoreh\n7yfilpma\n5tfevres\n6thevres\n4r081\n5a-morf\n6tskcor-a-si\n5b\n6asnd\n5ediverp-yb-detsoh.saap\n9orpnwo\n7ner.ppa\n:no\n6ebevres\n7nigne-na-si\n6ggolb-a-si\n6hcaet-a-si\n7pargotohp-a-si\n6krow-drah-a-si\n6ngised-a-si\n7iartlanosrep-a-si\n9tretne-na-si\n7nurppaswa.*\n6pacsdnal-a-si\n7eekkoob-a-si\n6retac-a-si\n6subq\n6tnecysrab\n8iap-a-si\n8uh-a-si\n6vres-ki.cpj-rev-duolcj\n>duolcj\n;sndnyd\n<pvtsaf\n:bdym\n:inim\n:nmad\n:pc\n:sak\n6yalp-a-si\n7wal-a-si\n6zilibomdeepsegap\n5g\n5ituob\n5mgrp.nex\n5o-morf\n6sivdalaicnanif-a-si\n6tareleccalabolgswa\n7ca-na-si\n8od-a-si\n7susaym\n5p-morf\n5uas-o-nyd\n6etsoh.duolc-gar\n<hc-duolc-gar\n7ugolb-nom-tse\n6omuhevres\n4saapod\n6ilanyd\n9snd\n6nduolcym\n7ymsd\n6vnacremarf\n5bbevres\n5cip-sndnyd\n8evres\n7tcatytiruces\n5dylimaf\n5ecapsnaecolatigid.*\n7ived-anelab\n6itilitu3\n6lahw-eht-sevas\n6mag-otni-si\n6tiiis\n8sro\n7yskciuq\n6ugaelyajyarg\n5fpi-eralfduolc\n9fc\n5iht2tniop\n6murud\n6paelgoog\n8tneltneg\n5jfac\n5k-morf\n6aerf-ten\n6colbegrof\n:pohsym\n6nilkaerts\n5m-morf\n5nd-pmet\n7d-pi\n8yard\n7golb\n7htiwssem\n7mood\n7tog\n6kselp\n6nyd\n6ootrac-otni-si\n5o-xobeerf\n6xobeerf\n5ppa-avnac\n8duolcelcaro.*\n=vogelcaro.*\n8raeghtua\n8swa\n8tikria\n9neg\n5rac-otni-si\n6entrap-paelut\n7tsohmaerd\n5sel-rof-slles\n7rtca-na-si\n6ibodym\n5tcejboedonil.*\n;rtluv.*\n6nemelepiuq.*\n6saeb-cihtym.allicno\nCzno\nBilay\nBlacarac\nBregitnef\nDmotsuc\nBsv\nBtoleco\nBx\nCnihps\nDyl\n5u\n5wanozama.1-3s\n@etupmoc.*\n@htron-ue-3s\nH.3s\nI9duolc-swa.stessa-weivbew\nO.sfv\nQtessa-weivbew\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nStniopssecca-3s\nItniopssecca-3s\nBuos-em-3s\nH.3s\nI9duolc-swa.stessa-weivbew\nO.sfv\nQtessa-weivbew\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nStniopssecca-3s\nItniopssecca-3s\nFfa.3s\nI9duolc-swa.stessa-weivbew\nO.sfv\nQtessa-weivbew\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nSetisbew-3s\nStniopssecca-3s\nItniopssecca-3s\nFpa-3s\nH.3s\nI9duolc-swa.stessa-weivbew\nO.sfv\nQtessa-weivbew\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nSetisbew-3s\nStniopssecca-3s\nItniopssecca-3s\nIyawetag-scitylana\nFue.3s\nI9duolc-swa.stessa-weivbew\nO.sfv\nQtessa-weivbew\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nSetisbew-3s\nStniopssecca-3s\nItniopssecca-3s\n@lanretxe-3s\nBrtnec-ac-3s\nJ.3s\nK9duolc-swa.stessa-weivbew\nQ.sfv\nStessa-weivbew\nKadbmal-tcejbo-3s\nKdorp-iupparme\nPoidutsrme\nPskoobetonrme\nKetisbew-3s\nKipa-etucexe\nKkcatslaud.3s\nUetisbew-3s\nUspif-3s\nZtniopssecca-3s\nUtniopssecca-3s\nKspif-3s\nPtniopssecca-3s\nKtniopssecca-3s\nHem.3s\nKadbmal-tcejbo-3s\nKdorp-iupparme\nPoidutsrme\nPskoobetonrme\nKetisbew-3s\nKipa-etucexe\nKkcatslaud.3s\nUetisbew-3s\nUtniopssecca-3s\nKtniopssecca-3s\nHli.3s\nK9duolc-swa.stessa-weivbew\nQ.sfv\nKadbmal-tcejbo-3s\nKdorp-iupparme\nPoidutsrme\nPskoobetonrme\nKetisbew-3s\nKipa-etucexe\nKkcatslaud.3s\nUetisbew-3s\nUtniopssecca-3s\nKtniopssecca-3s\nHue-3s\nJ.3s\nK9duolc-swa.stessa-weivbew\nQ.sfv\nStessa-weivbew\nKadbmal-tcejbo-3s\nKdorp-iupparme\nPoidutsrme\nPskoobetonrme\nKetisbew-3s\nKipa-etucexe\nKkcatslaud.3s\nUetisbew-3s\nUtniopssecca-3s\nKtniopssecca-3s\nKyawetag-scitylana\n@tsae-as-3s\nHetisbew-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRtniopssecca-3s\nHtniopssecca-3s\nEpa-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRtniopssecca-3s\nHtniopssecca-3s\nEsu\nG-etisbew-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdetacerped-3s\nIorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRspif-3s\nWtniopssecca-3s\nRtniopssecca-3s\nHspif-3s\nMtniopssecca-3s\nHtniopssecca-3s\nHyawetag-scitylana\nEvog-su-3s\nLspif-3s\nK.3s\nLadbmal-tcejbo-3s\nLdorp-iupparme\nQoidutsrme\nQskoobetonrme\nLetisbew-3s\nLipa-etucexe\nLkcatslaud.3s\nVspif-3s\n[tniopssecca-3s\nVtniopssecca-3s\nLspif-3s\nQtniopssecca-3s\nLtniopssecca-3s\nDhtron-pa-3s\nMetisbew-3s\nL.3s\nM9duolc-swa.stessa-weivbew\nS.sfv\nUtessa-weivbew\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nMyawetag-scitylana\nFuos-pa-3s\nMetisbew-3s\nL.3s\nM9duolc-swa.stessa-weivbew\nS.sfv\nUtessa-weivbew\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nMyawetag-scitylana\nBew-ac.3s\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRspif-3s\nWtniopssecca-3s\nRtniopssecca-3s\nHspif-3s\nMtniopssecca-3s\nHtniopssecca-3s\nEsu-3s\nHetisbew-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRspif-3s\nWtniopssecca-3s\nRtniopssecca-3s\nHspif-3s\nMtniopssecca-3s\nHtniopssecca-3s\nEue-3s\nHetisbew-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdetacerped-3s\nIorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRtniopssecca-3s\nHtniopssecca-3s\nHyawetag-scitylana\nEvog-su-3s\nLetisbew-3s\nLspif-3s\nK.3s\nLadbmal-tcejbo-3s\nLdorp-iupparme\nQoidutsrme\nQskoobetonrme\nLetisbew-3s\nLipa-etucexe\nLkcatslaud.3s\nVspif-3s\n[tniopssecca-3s\nVtniopssecca-3s\nLspif-3s\nQtniopssecca-3s\nLtniopssecca-3s\n>2-htuos-pa.3s\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nSetisbew-3s\nStniopssecca-3s\nItniopssecca-3s\nFue.3s\nIadbmal-tcejbo-3s\nIdorp-iupparme\nNoidutsrme\nNskoobetonrme\nIetisbew-3s\nIipa-etucexe\nIkcatslaud.3s\nSetisbew-3s\nStniopssecca-3s\nItniopssecca-3s\n@lartnec-ue.3s\nKadbmal-tcejbo-3s\nKdorp-iupparme\nPoidutsrme\nPskoobetonrme\nKetisbew-3s\nKipa-etucexe\nKkcatslaud.3s\nUetisbew-3s\nUtniopssecca-3s\nKtniopssecca-3s\n@tsae-su-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdetacerped-3s\nIorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRspif-3s\nWtniopssecca-3s\nRtniopssecca-3s\nHspif-3s\nMtniopssecca-3s\nHtniopssecca-3s\nHyawetag-scitylana\nDhtron-pa-3s\nL.3s\nM9duolc-swa.stessa-weivbew\nS.sfv\nUtessa-weivbew\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nMyawetag-scitylana\nFuos-pa-3s\nMetisbew-3s\nL.3s\nM9duolc-swa.stessa-weivbew\nS.sfv\nUtessa-weivbew\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nMyawetag-scitylana\nBew-su-3s\nHetisbew-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdetacerped-3s\nIorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRspif-3s\nWtniopssecca-3s\nRtniopssecca-3s\nHspif-3s\nMtniopssecca-3s\nHtniopssecca-3s\nHyawetag-scitylana\nEue-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRtniopssecca-3s\nHtniopssecca-3s\n>3-tsaehtron-pa-3s\nL.3s\nM9duolc-swa.stessa-weivbew\nS.sfv\nUtessa-weivbew\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nFuos-pa.3s\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\nBew-ue-3s\nG.3s\nH9duolc-swa.stessa-weivbew\nN.sfv\nPtessa-weivbew\nHadbmal-tcejbo-3s\nHdorp-iupparme\nMoidutsrme\nMskoobetonrme\nHetisbew-3s\nHipa-etucexe\nHkcatslaud.3s\nRetisbew-3s\nRtniopssecca-3s\nHtniopssecca-3s\n?s\n>4-tsaehtuos-pa.3s\nMadbmal-tcejbo-3s\nMdorp-iupparme\nRoidutsrme\nRskoobetonrme\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\n>5-tsaehtuos-pa.3s\nMadbmal-tcejbo-3s\nMdetacerped-3s\nMetisbew-3s\nMipa-etucexe\nMkcatslaud.3s\nWetisbew-3s\nWtniopssecca-3s\nMtniopssecca-3s\n>ble.*\n>etupmoc.*\n>labolg-3s.tniopssecca.parm\n>wolfria.1-htron-ue.*\nJuos-em.*\nNfa.*\nNpa.*\nNue.*\nHlartnec-ac.*\nPem.*\nPli.*\nPue.*\nHtsae-as.*\nMpa.*\nMsu.*\nLhtron-pa.*\nNuos-pa.*\nJew-ac.*\nMsu.*\nMue.*\nF2-htuos-pa.*\nNue.*\nHlartnec-ue.*\nHtsae-su.*\nLhtron-pa.*\nNuos-pa.*\nJew-su.*\nMue.*\nF3-tsaehtron-pa.*\nNuos-pa.*\nJew-ue.*\nF4-tsaehtuos-pa.*\n5yasdrocsid\n4tarcomed-a-si\n5c-morf\n6etedatad.ecnatsni\n?omed\n5eel-si\n8rebu-si\n5hgilfhtiwletoh\n5i\n6batym\n5m-morf\n5natnuocca-na-si\n6eduts-a-si\n7r-ot-ecaps\n7tnocresubuhtig\n?ecapsppa\n@donil.pi\n@lbavresbo.citats\n@vat\n?kaerts\n?pl\n7yoj.snc.*\n5opsedoc\n8golb\n8ppa\n;.r.*\n5sihcrana-a-si\n>na-si\n7laicos-a-si\n7pareht-a-si\n7tra-na-si\n7xetnod\n;seod\n6ohpiym\n8sfn\n5u-morf\n6nyekcoh-asi\n5v-morf\n4u-rof-slles\n54\n5a-sppatikria\n5e\n5oynahtretramssi\n5r\n6ug-a-si\n4vn-morf\n5rdlf\n5w-morf\n4wolpwons-yrt\n6zok\n5ww100\n4xbsbf.sppa\n5em\n5inuemoh\n5t-morf\n5unilemoh\n4yabnx\n9.2u\n:lacol-2u\n6lerottad\n7pezam\n6wetag-llawerif\n5dnacsekil\n5fipohsym\n5k-morf\n6niksisnd\n5raidanetah\n6otceridevitcaym\n5ugoo\n5w-morf\n5xalagkeeg\n6orpmapson.duolc\n4zesdrocsid\n5tilbcitats-proc-w\n@ssellaitnederc-w\n@w\n2m.dni\n1p.eman\n3nwo\n1raf.jrots\n1t.gro\n3lim\n3moc\n5n\n3oc\n3ten\n3ude\n3vog\n1z.ca\n3gro\n3hcs\n3lim\n3moc\n3oc\n4fni\n3ten\n3ude\n3vog\n3zib\n0nb.gro\n3moc\n3oc\n3ten\n3ude\n3vog\n1c.ah\n3bh\n3ca\n4s\n3dg\n4s\n4uolcpanqym\n3eh\n4tisavnac.ym.*\n3gro\n3ha\n4q\n4s\n5.sa\n3ih\n3jb\n4f\n4t\n4x\n4z\n3kh\n3lh\n4im\n4j\n3mn\n4oc\n6.rekamegas.1-htron-nc.koobeton\nLoiduts\nCtsewhtron-nc.koobeton\nPoiduts\n7swanozama.1-htron-nc.3s\nLadbmal-tcejbo-3s\nLdetacerped-3s\nMorp-iupparme\nQoidutsrme\nQskoobetonrme\nLetisbew-3s\nLipa-etucexe\nLkcatslaud.3s\nVetisbew-3s\nVtniopssecca-3s\nLtniopssecca-3s\nCtsewhtron-nc.3s\nPadbmal-tcejbo-3s\nPdorp-iupparme\nUoidutsrme\nUskoobetonrme\nPetisbew-3s\nPipa-etucexe\nPkcatslaud.3s\nZtniopssecca-3s\nPtniopssecca-3s\nAbe.1-htron-nc\nFtsewhtron-nc\nBle.*\nAetupmoc.*\nAwolfria.1-htron-nc.*\nKtsewhtron-nc.*\n3nh\n4l\n4s\n4y\n3om\n3qc\n3sg\n4j\n4ppa-avnac\n3tcennockciuq.tcerid\n4en\n3ude\n3vog\n3wt\n3xg\n4j\n4n\n4s\n3zg\n4x\n3司公\n3絡網\n3络网\n1dg.ypnc\n1g.ca\n3gro\n3moc\n3ten\n3ude\n3vog\n2ised.cihparg\n7ssb\n1h.bog\n3gro\n3lim\n3moc\n3ten\n3ude\n1i.ac\n3bew\n3ca\n4in\n3dni\n3em\n4sabapus\n3g5\n46\n4p\n4ro\n3ia\n4hled\n3ku\n3levart\n4im\n3ma\n4oc\n4rif\n3nc\n4eg\n3oc\n4fni\n4i\n4rp\n3pooc\n4u\n3rahib\n4d\n4e\n3sc\n4er\n4nduolc\n4senisub\n4u\n3tarajug\n4en\n6retni\n4ni\n4opsgolb\n4sop\n3ude\n3vog\n4t\n3ysrab\n3zib\n1k.gro\n3ten\n3ude\n3vog\n1m.cyn\n3gro\n3ude\n3vog\n1oitacude.oc\n1p.gro\n3oc\n3ten\n3ude\n3vog\n1s.gro\n3moc\n3osrep\n3topsgolb\n4ra\n3ude\n3vinu\n4uog\n1t.dni\n4uolcegnaro\n3gro\n3ltni\n3moc\n6nim\n4siruot\n3nif\n3ofni\n4srep\n3sne\n3tan\n4en\n3vog\n1ur.bdnevar\n4dliub.*\n4edoc.*\n5sabatad.*\n4lav.bew\n8sserpxe\n5per\n4noitargim.*\n4retropno\n4srevres\n4tikcats\n5nempoleved\n4xiw\n1v.alnos\n4ohhnahk\n:t\n3ca\n4ouhphnib\n4uhphniv\n3di\n3eman\n4rtneb\n4uhneihtauht\n3gnaboac\n6igah\n8cab\n8na\n9eik\n;t\n8uah\n6nad\n6rtcos\n6uqneyut\n5odmal\n6hpiah\n6lhniv\n6nkad\n6udhnib\n8iah\n4ro\n3hnibaoh\n7gnauq\n7hnin\n7iaht\n6dhnib\n7man\n6mihcohohphnaht\n6ncab\n7gnauq\n7yat\n6tah\n6vart\n4tlaeh\n3ia\n5bney\n5coal\n5gngnauq\n5laig\n5ngnod\n4onah\n4rtgnauq\n3kalkad\n3manah\n6gnauq\n4oc\n4utnok\n3naehgn\n5gnol\n5kcab\n5uhthnib\n;n\n4eibneid\n5ygnuh\n6ugniaht\n7hp\n4osgnal\n3ofni\n4htnac\n6uhp\n4i\n4rp\n3pahtgnod\n3ten\n4ni\n4opsgolb\n3uahcial\n5mac\n5tgnuv-airab\n4de\n4eilcab\n3vog\n3zib\n0oa.bp\n3de\n3go\n4ro\n3oc\n3ti\n3ude\n3vg\n4og\n1b.acisum\n6tilop\n4icarcomed\n6neic\n5goloce\n9ncet\n5medaca\n6onoce\n5rtap\n7sudni\n5vilob\n4negidni\n5icidem\n4serpme\n4tsiver\n4vitarepooc\n3bew\n4og\n3dulas\n3erbmon\n4tra\n6oped\n8snart\n3golb\n4ro\n3ikiw\n3lanoicanirulp\n8seforp\n5rutan\n4im\n3moc\n3ofni\n4lbeup\n4rga\n4tneimivom\n3saiciton\n3taskt\n4en\n4ni\n3ude\n3vt\n1c.drc\n5rac\n3esabapus\n3gro\n3ipym\n3lim\n4per\n7.di\n3moc\n6.topsgolb\n5n\n3pato.*\n3segapdael\n8l\n3t4n\n4en\n4ilperdellawerif\nC.di\n5mx.*\n3ude\n3vog\n1d.bew\n4og\n3dls\n3gro\n3lim\n3moc\n3ten\n4ra\n3ude\n3vog\n1fni.dlawttim\n5egdelwonk-fo-lerrab\nClerrab\n7ellocevoli\n6ht-skorg\n6rom-rof-ereh\n6tadpusn\n=d\n5llatiswonk\n5macrvd\n5ofni-v\n5pi-on\n7fles\n6ohbew\n5revres3opyt\n;dlawttim\n6uo-rof\n5siht-skorg\n6nd-cimanyd\n8nyd\n8uolc\n5tsrifyam\n5ysrab\n5zmurof\n1i.8302\n3aminifed\n4tad-b\n3baltig\n4uhtig\n3czh\n3detpyrcs.tneilc\n4raobelgaeb\n4uolcropav\n5rd\n3ecivedniser\n4donppad.sndnyd\n7repyh\n4egipa\n4lacsnoom.*\n5ej\n4nilnigol\n4sufxob\n4tibeulb\n6snoehtnap\n5newtu\n5ybeeb.saap\n4varb.s.*\n3gnalkrad\n5igatsniser.secived\n6tsoh-br.etis\n:ytsoh\n4ro\n3ilpu\n3kcoregrof.di\n4orgn\n8.as\n9ni\n9pa\n:j\n9su\n9ua\n:e\n4ramytefasresworb\n3lim\n3moc\n5n\n3naicisum\n4mtsp\n8.kcom\n4roca-no.*\n4yded\n3oc\n4idutsxiw\n5r-no.*\n4toq\n3popilol\n4pa-arusah\n6etybeeb.1dkes\n3reniatnoceruza.*\n5tsneum-hf\n5vrescisab\n9lautriv\n4ial.sppa\n3s3k-no.*\n4codehtdaer\n4gnihtbew\n4nemeis-om\n4olots.*\n4pparevelc\n4tacdnas\n5ekcit\n3tekcubtib\n5n\n6otorp\n4ibelet\n5detfihs\n5gude\n5kecaps\n4raedon.egats\n4setwolfbew\n5udgniht.cersid.dvreser\nDtsuc\n=dorp.tsuc\n=gnitset.dvreser\nEtsuc\n=ved.dvreser\nAtsuc\n3ude\n3vgib.0ku\n4og\n3whs\n4olfbew\n3xbdrym\n4cq\n6.sys.*\n4rotide\n3ysrab\n1j.dhp\n3gne\n4ro\n3hcs\n3ia\n4rga\n3lim\n3mf\n4oc\n3rep\n3ten\n3ude\n3vog\n4t\n1m.gro\n3moc\n3ten\n3ude\n3vog\n1n.aa\n5.sg\n4ddo\n5iisevvad\n5lov\n5narts\n5uas\n4gav\n5ev\n5lot\n5rajnevvad\n9u\n6ájnevvad\n9u\n4h\n4jddadab\n5sel\n4kel\n5hojsarak\n8šárák\n5iivagnael\n<g\n:ŋael\n;ág\n8ran\n4lf\n5lahrevo\n5oms\n6s\n5sennev\n5us\n5øms\n4muar\n4nar\n7-i-om\n7f\n7t\n6t\n5douvsatvid\n5kiv\n5mos\n6øs\n5nod\n6ød\n5ra\n5sen\n5taouvatheig\n6ouvacchab\n=áb\n;hab\n<áb\n:n\n9iag\n:ág\n9samo\n;ttvid\n9án\n5ærf\n7t\n4ppol\n4ristu\n5kua\n5olf\n5tih\n4sans\n6ons\n5iar\n6erdron\n8ros\n9øs\n6ár\n5lag\n7h\n5mor\n8t\n5sir\n5uf\n5åns\n4tkoulonka\n:ŋká\n5la\n5saeframmah\n:ámmáh\n6orf\n6ro\n7ø\n4v\n5.sg\n5ledatskork\n5reiks\n4yorf\n5ørf\n3dareh\n8nnivk\n8sdork\n:ørk\n8uas\n5tsebi\n8kkar\n8llyh\n8nnan\n7gort\n8ørt\n7kalf\n8irderf\n7levev\n7mirg\n7obegah\n;æh\n7rah\n8ejg\n4ie\n6rah\n6setivk\n7ladman\n4lofros\n8øs\n7tsev.ednas\n9o.relav\n9ø.relåv\n4nal-erdnos\n<øs\n;ron\n7adroh.so\n7dron.ob\n<yoreh\n=øreh\n<øb\n7em\n9lejh\n8proj\n:øj\n8vi\n7gyb\n7naks\n8åks\n7oh-goksrua\n8rf\n7ro\n8ua\n8ø\n7tros\n7øh-goksrua\n6rts\n9edevt\n:lab\n:mloh\n6sellil\n7naitsirk\n7rof\n5ul\n7os\n6s\n7dim\n8lejt\n7eguah\n8la\n9å\n7kkoh\n7lavk\n7naitsirk\n7raf\n8ege\n:ie\n7tef\n7yonnorb\n8ønnørb\n4rablavs\n;.sg\n6geppo\n7la\n5ojfa\n9dniv\n9k\n9vk\n8die\n8ednas\n9kkelf\n8llins\n8riel\n9ots\n8slab\n9tab\n:åb\n9yt\n8å\n9k\n8ævk\n7les\n6ts\n5ågeppo\n7lå\n4ureksub.sen\n3edar\n5isemmejh321\n5lom\n5rof\n6øf\n5år\n4ggyr\n5nats\n4imeuvejsemaan\n>åån\n9sekaal\n5rjea\n4jdef\n6oks\n5les\n4keraom\n7åom\n5hgnaark\n9årk\n5iregnir\n5kot\n8s\n5sig\n6uaf\n4lbmab\n5kyb\n5lav\n6ehtats\n5oh\n4mit\n5ojt\n5øjt\n4narg\n5gos\n6øs\n5meh\n5reil\n5te\n5ummok\n5yrb\n4rdils-ertsev\n>yo\n?ø\n5ua\n5vod\n4saans\n6åns\n4trobraa\n5spaav\n4urg\n3fo\n5.sg\n5h\n4s\n5.sg\n4v\n5.sg\n3gallor\n5vegnal\n7lreb\n4nav\n7snellu\n5org\n4oksdie\n7mor\n8ør\n7nerol\n:øl\n7ro\n8ø\n4reb\n7adnar\n7edyps\n7sdie\n8elf\n8gnok\n8not\n9øt\n5obspras\n4uahatsla\n4åvegnal\n7lreb\n3ha\n5.sg\n3iehsragev\n8ågev\n5rf\n4khavlaraeb\n6ávlaraeb\n5s\n4lma\n6å\n4mpouvtalam\n<ám\n4pphal\n7ál\n4rrounaddleid\n4ssaneve\n4ššáneve\n3kabord\n6ørd\n5jks\n5lleis\n4iv\n6aklejps\n6lam\n7evs\n7u\n6mag\n6nel\n6ojg\n6ral\n8n\n7epok\n7iel\n7yor\n8ør\n6sah\n7kel\n7om\n6øjg\n4kabene\n4ojsarak\n4ramdeh.relav\n>åv\n;so\n7elet.ob\n<øb\n8ra\n4åjks\n3la\n5danrus\n6dnumurb\n7ron\n6egnard\n7nte\n7smeh\n8sin\n7ttin\n6gis\n7nyl\n6kro\n6lem\n7lejfttah\n8of\n7uag-ertdim\n8s\n6nam\n7era\n7gos\n7ib\n8nroh\n8r\n7kos\n7nus\n7oj\n6o-dron\n8ros\n9øs\n6ppo\n6ra\n8l\n8nram\n7egne\n8l\n8v\n7is\n7ojts\n8ts\n7ua-dron\n:ros\n;øs\n8h\n7å\n7æl\n7øjts\n6sejg\n8nivk\n8ryf\n7kav\n7mor-go-erom.ednas\nCyoreh\n@øm.ednas\nCyøreh\n7uag\n6tlas\n7rajh\n7suan\n6vla\n8e-rots\n7u-go-eron\n6yt\n5ksedlig\n5resa\n8å\n4bibeklof\n7seklyf\n4es\n6dah\n4h\n5.sg\n4im\n5syrt\n4lejf\n5ovetsua\n7gnit\n7ksa\n7sdie\n4n\n5.sg\n4o\n5.sg\n5boh\n5g\n5h\n4r\n5.sg\n4å\n5ksedlig\n4øboh\n3marah\n5vk\n4f\n5.sg\n4h\n5.sg\n4iehdnort\n7rtsua\n7ssej\n6rkrejb\n5ksa\n4ol\n4t\n5.sg\n4udom\n5esum\n5rab\n6drejg\n6evle\n6os\n6uh\n6æb\n6øs\n5ttals\n3nagav\n6okssman\n6åv\n5jlis\n5or\n5rg\n6rev\n4eddosen\n8ton\n6lah\n6ragyo\n:ø\n7ojfsam\n5giets\n6nalas\n9lab\n8navk\n9ævk\n8targ\n9ddosen\n8val\n9essov\n7idol\n9øl\n8lar\n9ær\n7yl\n6reb\n5iks\n5ksrot\n6yor\n7ør\n5ladgnos\n8ner\n9ojm\n9øjm\n8om\n7tloh\n6ug\n6åtloh\n5mmard\n5ojsom\n8sendnas\n5ppolg\n5slahsladrojts\n>øjts\n6o\n5tol\n7t-ertsev\n=o\n=ø\n6roh\n6øl\n5vlykkys\n8nav\n5yam-naj\n<.sg\n5øjsom\n8sendnas\n4gorf\n5ujb\n4idnaort\n5vnarg\n4kob\n4ladendua\n4maherka\n:å\n4nit\n5urgsrop\n4orf-dron\n8ros\n9øs\n4raieb\n5evats\n4sfev\n4uaks\n4yrts\n3oc\n4dob\n5rav\n4ievs\n4kssouf\n4lmob\n6øb\n5ousadna\n8echac\n;áč\n5so\n7.sg\n4msdeks\n4niekotuak\n4regark\n5olf\n5yoso\n6øso\n4sdav\n5mort\n3ped\n4ohsdaerpsym\n4pakdron\n5elk\n3raddjab\n8áb\n6iab\n5jtif\n5luag\n5mah\n5vsyt\n4egnakiel\n9ro\n8merb\n8nat\n9mas\n8rav-ros\n=øs\n8srop\n8talf\n8vats\n9el\n8yoh\n9øh\n7ivsgnok\n5il\n5jkniets\n5kanvej\n7rem\n7sgnir\n8nellu\n6ie-erden\n;vo\n<ø\n6ram\n6sa\n6årem\n5lajf\n7vh\n5mbah\n7áh\n6mahellil\n5nnul\n5tsloj\n8øj\n7ul\n5yo\n6ø\n4impah\n7áh\n4m\n5.sg\n4osir\n4t\n5.sg\n4ádiáb\n4ævsyt\n4øsir\n3sadnil\n4endnas\n6edga\n7krib\n:k\n8som\n7ve\n6meh\n8jg\n6nroh-go-ejve\n6sa\n7ednil\n7ko\n8ø\n7of\n7yt\n7å\n6tsev\n4gv\n4hf\n4igaval\n4oror\n6ør\n5sman\n4sofenoh\n9øh\n6m\n6v\n4uhlem\n6sreka.sen\n4å\n5dnil\n3tabaol\n5gaov\n6grav\n5jjrav-attam\n8áv-attám\n5lab\n7s\n6ás\n5soum\n5ts\n5veib\n6our\n4ednalyoh\n:øh\n5f\n5snyt\n6rokomsdeks\n6sen\n5vtpiks\n4inaks\n6áks\n4lohar\n7år\n4n\n5.sg\n4oma\n6å\n5psgolb\n4s\n5.sg\n5efremmah\n5or\n5ør\n4terdi\n4ábaol\n5ggráv\n5láb\n7s\n5soum\n5veib\n3ub\n5.sg\n5alk\n5edna\n6gnir\n6nner\n5les\n5ælk\n4drab\n7eb\n4gnasrop\n5vi\n5ŋásrop\n4jdaehala\n;á\n5jedub\n5varekkhar\n6árekkhár\n4ksiouf\n4ndiaegadvoug\n5taed\n3virp\n4leslam\n8åm\n3ybessen\n5nart\n5sebel\n5tsev\n4odar\n6na\n8s\n6or\n5gavtsev\n5krajb\n6sa\n5lem\n5mrak\n5nart\n6nif\n7orb\n5ramah\n7n\n7v\n6edni\n7tso\n8ton\n7va\n6ul\n6yd\n5sam\n6enner\n6gav\n6lrak\n6tivk\n5vrejks\n4ødar\n6na\n8s\n6ør\n5gåvtsev\n5krajb\n6sa\n5lem\n5mrak\n5nart\n6nif\n7ørb\n5redni\n7tso\n8tøn\n7va\n6ul\n6yd\n6æn\n7v\n5senner\n6gåv\n6tivk\n6åm\n5vrejks\n3áslág\n4tlá\n4vreiks\n3ågåv\n4h\n4jddådåb\n4lf\n3ødob\n5rav\n4regark\n5olf\n4sdav\n5mort\n1r.cer\n3erots\n3gro\n3moc\n5n\n4rif\n4t\n3oc\n4fni\n3pohs\n3stra\n3tn\n4opsgolb\n3www\n3ysrab\n2ea.aac\n6cgd\n6idem\n5bulc\n9orea\n5ciffartria\n7taborea\n5ecalptekram\n7nallievrus-ria\n:ubma\n9netniam\n9rusni\n8erefnoc\n6gnahcxe\n6mordorea\n6nigne\n8lria\n8zagam\n6rawtfos\n5gnidart\n9ilg\n<arap\n<gnah\n8ldnahdnuorg\n9ledom\n8noollab\n8retac\n8sael\n8tlusnoc\n9uhcarap\n8vidyks\n5hcraeser\n5ixat\n5lanruoj\n6euf\n6icnuoc\n6ortnoc\n<-ciffart-ria\n5ngised\n6oinu\n8tacifitrec\n:ercer\n:gitsevni-tnedicca\n<van\n:icossa\n@-regnessap\n;valivic\n:redef\n9cudorp\n9neverp-tnedicca\n5ograc\n5pihsnoipmahc\n6uorg\n:gnikrow\n5redart\n7enigne\n7korb\n7niart\n7trahc\n6ohtua\n7tacude\n5scitsigol\n6ecivres\n7r\n6krow\n6serp\n:xe\n6tnega\n5tfarcria\n;otor\n6hgierf\n9lf\n:orcim\n6liubemoh\n6natlusnoc\n7eduts\n8mniatretne\n:revog\n9piuqe\n6olip\n6ropria\n6silanruoj\n8tneics\n5werc\n6ohs\n5ycnegreme\n6dobper\n6tefas\n2p.aaa\n5ca\n5pc\n4dem\n4gne\n4korgn\n4rab\n5uj\n4snduolc\n5rahc21\n4tacova\n5cca\n5hcer\n4wal\n4ysrab\n1s.em\n3gro\n3moc\n3syevrus\n3ten\n3ude\n3vog\n1t.0x\n3116\n3ayo\n3gro\n3lim\n3moc\n3sulpnpv\n3tcennockciuq.tcerid\n4en\n3ude\n3vog\n0pg.gro\n3ibom\n3moc\n3ossa\n3ten\n3ude\n1ir.nalc\n1j.0g0\n4j0\n4o0o\n4t0\n3aad\n4bats\n5ihc\n8.abihciakoy\n:don\n:mahim\n<yeragan\n>tat\n:rabom\n<gan\n<hihci\n;uagedos\n<kas\n<ustak\n:sos\n;ufomihs\n:tamihcay\n;iran\n:wagimanah\n?o\n=omak\n<kihci\n<zustum\n;ihsak\n:yagamak\n;imonihci\n9eakas\n:nagot\n9iazni\n:esohc\n:hasa\n;sabanuf\n<ohc\n:kato\n<zok\n:musi\n:orihs\n:rakihabihsokoy\n;odim\n<tak\n;ukujuk\n:usihs\n9nanohc\n=yk\n9odiakustoy\n;ustam\n:hsonhot\n:karihs\n<t\n;iba\n:nihsaran\n:sobimanim\n:tasarihsimao\n=imot\n:uhc\n:yihcay\n9ukujno\n:sayaru\n;timik\n<tuf\n:zarasik\n4ccah\n5ed\n4gas\n7.agas\n9matamah\n;yik\n:ihsak\n9rat\n9tagatik\n;hatik\n:ira\n=ihsin\n8ekaira\n9nimimak\n8iakneg\n9garuyk\n:o\n9hcamo\n;uo\n:siorihs\n9kaznak\n9modukuf\n9ragonihsoy\n;mi\n8nezih\n8ukat\n:ohuok\n9sot\n:tarak\n5ihs\n8.akok\n:mahagan\n<yirom\n;ihsakat\n:rabiam\n:wagoton\n9emiharot\n:nokih\n9houyr\n9iazaihsin\n:esok\n:kustakat\n:moihsagih\n9namihcahimo\n;nok\n9ohsia\n:mag\n:tasoyot\n;ok\n;tir\n9usay\n;tasuk\n<o\n4kaso\n8.adawihsik\n;eki\n:kanoyot\n<sakaayahihc\n=oihsagih\n;oadat\n;uziak\n:mayas\n?akaso\n;odak\n:rabustam\n<wihsak\n;ediijuf\n:takarih\n;ik\n<us\n:wagayen\n=odoyihsagih\n9eson\n:tawanojihs\n9honim\n9iakas\n:hcugirom\n;sayabadnot\n<iakat\n>t\n=n\n<oyimusihsagih\n:karabi\n<sim\n;ustakat\n:muzi\n:rijat\n;otamuk\n9nanak\n<nah\n=es\n9oay\n:naganihcawak\n<simuzi\n<tak\n;eba\n;ikibah\n;oyot\n:tanim\n;iad\n;omamihs\n:uhc\n9ustoimuzi\n<tes\n5oukuf\n:.adamay\n=eos\n<gno\n=ok\n=usak\n<hiku\n<kawayim\n=uzii\n<makan\n>yasih\n?im\n<rawak\n<tagon\n>kah\n@num\n@t\n=umo\n<wagakan\n@nay\n@t\n?ias\n>ko\n@rih\n<yihsa\n=usak\n;emay\n=uruk\n<taruk\n<us\n;ianohs\n=raihcat\n<goruk\n<hcukuf\n=sagih\n?hukuy\n>in\n<kagako\n>muzim\n=iust\n=o\n=ustani\n<manim\n=otihsoynihs\n=u\n<rogo\n=ugasas\n<usu\n;nesiek\n=zub\n?kihc\n;ogukihc\n<hak\n=ot\n=ukihc\n<jono\n=ukihc\n<kayim\n<nihsukihc\n<to\n<uhc\n;ufiazad\n<gnihs\n<stoyot\n7zihs\n;.abmetog\n=damihs\n>eijuf\n>ihsoy\n>omihs\n=kouzihs\n=mihsim\n=rabiah\n?honikam\n=tawi\n=wagekak\n@ukik\n?kijuf\n=yimonijuf\n<iara\n>sok\n=hcamirom\n=juf\n=kazeamo\n@ustam\n=mannak\n?ta\n=nukonuzi\n=orukuf\n<nohenawak\n<onosus\n=ti\n<ustamamah\n=zamun\n?wak\n>i\n?ay\n?ihsagih\nBin\n@manim\n?mihs\n4mahokoy.*\n6tias\n:.adihsoy\n=ot\n=usah\n<kadih\n>sa\n=oarihs\n>s\n<matias\n>yas\n?orom\n@tah\n?ustamihsagih\n=ihsagurust\n>jawak\n=uri\n<ni\n<wageko\n@man\n?ikot\n?o\n>kara\n?ihsoy\n@mak\n>ru\n>zorokot\n<yagamuk\n?ihsok\n?otah\n>kuf\n=imo\n<ziin\n;ebakusak\n<ogawak\n<sogo\n<ttas\n<zokoy\n;ibaraw\n<hcugawak\n=soyim\n>ubustam\n<iroy\n<kato\n=ihs\n=uk\n>stawi\n<makoyr\n=ihsoy\n>juf\n=uziimak\n;naznar\n;odakas\n<ihsay\n<jnoh\n<nago\n>nim\n=imijuf\n=nah\n=oy\n<rihsayim\n=otagan\n<tasim\nAak\n=igus\n=omatik\n<zak\n;ubihcihc\nCihsagih\n<sonuok\n<ynah\n6yakaw\n;.adira\n>notimak\n=kadih\n=maharihs\n@im\n?yakaw\nAtik\n@oduk\n=ruustakihcan\n?y\n=sauy\n=wagadira\nAzok\n@orih\n?konik\n=yok\n=zok\n<ebanat\n=dawi\n<igarustak\n=jiat\n=mani\n<naniak\n<obog\n=nimik\n=tasim\n>omihsah\nCuk\n<ugnihs\n9o\n:.ajos\n<koasak\n<mayako\n?ust\n=ihsayah\n<rabi\n=ukawaihsin\n<wiaka\n>nam\n;egakay\n<kaw\n;igan\n<hcukasa\n?otes\n=sahakat\n<kasim\n=ihsaruk\n<miin\n;nanemuk\n<ezib\n;ohsotas\n<jnihs\n<namat\n=imagak\n<ohs\n<uhcibik\n7ot\n9.adamay\n;got\n;koakat\n;mayetat\n>ot\n;nahoj\n;riat\n;wakiinakan\n?reman\n:ebayo\n<oruk\n:ihasa\n<ciimak\n<sahanuf\n;kuzanu\n;mani\n>ot\n<ih\n:nezuyn\n:otnan\n:uhcuf\n;stimukuf\n;zimi\n<ou\n5ihsogak\n<.amayuok\n?ihsogak\n>si\n>yonak\n=ebanawak\n>natakan\nAimanim\n?uka\n>tomoonihsin\n=iadnesamustas\n>kazarukam\n?oih\n>mama\n?uzi\n>usuy\n=nesi\n=oknik\n>os\n>tomustam\n=uzimurat\n9rih\n<.akan\n@s\n>mayukuf\n?ihsorihihsagih\n@jate\nAimakikaso\n>rabohs\n@hekat\nAim\n?es\n>tiak\n>wiad\n=ekato\n>ruk\n=ihciakustah\nAmono\nAnihs\n?sinares\n@oyim\n>manimasa\n>uk\n=negokikesnij\n=ognoh\n>namuk\n=uhcuf\n8ukot\n<.abihci\n>mihsukot\nCstamok\n@m\n>wagakan\n=egihsustam\n=igum\n>hcoganas\n?soyim\n>kijaw\n>manim\n?uzia\n>ukihsihs\n=nana\n@iak\n=onati\n>turan\n:uf\n<.abatuf\n>mato\n@yenak\nAirok\n?ihsim\nBukuf\n?os\n?uko\n>raboihsatik\n?uganat\n>takatik\n@mawak\n@rih\n>wagakus\nAemas\nAuy\n@kamat\nBrihs\nBsa\nAihsi\n@nah\n?ohs\n=egnabuzia\n>iman\n>tad\n@tii\n=iadnab\n>enet\n>hsagih\n@iimagak\n>kawi\n@zimuzi\n?ubay\n>minuk\n>rook\n?ustamay\n=nihsiat\n=ogetomo\n?ihsin\n?nan\n?omihs\n>no\n@duruf\n@rih\n>rihsawani\n>tamay\n@simuzia\n=urahim\n>stamakawuzia\n>ziaihsin\nAnay\n5nug\n8.abawak\n:doyihc\n:kanna\n;oihsoy\n=juf\n=mot\n:mayakat\n;ustagaihsagih\n:nihsatak\n;nak\n:rahonagan\n;nak\n;o\n;ukati\n<mamat\n:tamun\n;inomihs\n;o\n:wakubihs\n;iem\n;ohs\n9ihsabeam\n=yabetat\n:kasakat\n=esi\n:makanim\n;uzio\n:ogamust\n:rodim\n9ojonakan\n:neu\n;oyikust\n:tnihs\n9ukomnan\n:stasuk\n:yrik\n5rep\n4nibmab\n5nog\n5ob\n4ppacihc\n4ran\n7.abihsak\n9dakatotamay\n:u\n;o\n9guraki\n9mayatikimak\n@omihs\n<irokotamay\n:oki\n9rahihsak\n;n\n9wageson\n;knet\n8ekayim\n9ozamay\n9sog\n9ustim\n8iarukas\n:wak\n9garustak\n9hciomihs\n:sinawak\n9jo\n9kamnak\n;toruk\n9makawak\n9nos\n9rnet\n:otakat\n:ugeh\n8odna\n:oyo\n9gnas\n9jnihs\n9nihsoy\n?ihsagih\n9tomarawat\n9yrok\n6rikik\n4tagamay\n;.adihsio\n=katarihs\n>ourust\n=mayakan\nArum\n@enak\n@onimak\n=rukho\n=tagamay\nAnuf\n?hakat\n?kas\n=wagekas\n@orumam\n?kihsin\nAm\n?zanabo\n@enoy\n@ot\n=zuy\n<eagas\n=bonamay\n=dii\n=nihsagih\n=o\n<iagan\n>nohs\n=hasa\n>sinawak\n=nugo\n<odnet\n=jnihs\n=ynan\n<ukohak\n7iin\n:.aga\n<kium\n=oagan\n<munou\nAimanim\n<tabihs\n>giin\n=ioy\n<wagioti\n>kikes\n>zuy\n=irak\n<yijo\n;ekustim\n<mabust\n;ianiat\n<hcamakot\n<kazawihsak\n?omuzi\n<magat\n>karum\n=o\n;nanust\n<esog\n;odas\n<ihcot\n<jnas\n<kihay\n=oym\n<mak\n<naga\n<ries\n;uories\n<steoj\n5ika\n8.ago\n:kasok\n;oimak\n:tago\n>rihcah\n;ika\n>atik\n:waki\n;oyk\n9emojog\n:natim\n:suranihsagih\n:tado\n;okoy\n9ihsoyirom\n:magatak\n:naokimak\n9nesiad\n9ohakin\n:jnoh\n>iruy\n:nuzak\n:rihson\n:tasijuf\n>m\n:yjnoh\n9ukobmes\n:oppah\n7in\n6o\n7.adakatognub\n9masah\n:ihsemih\n9su\n9tekat\n:ih\n;o\n8eonokok\n9ustimak\n8ijih\n9kasinuk\n:ias\n:usu\n9mukust\n8onoognub\n8ufuy\n9juk\n9ppeb\n9suk\n5nayn\n4wagak\n9.amihsoan\n;rihotok\n;wagakihsagih\n?ya\n:emaguram\n:ijnonak\n<ustnez\n;kunas\n;monihcu\n:ohsonot\n;nnam\n;yotim\n:ustamakat\n=odat\n;zatu\n8nak\n;.adustam\n=kusokoy\n@tarih\n=maz\n=nibe\n=ragihsaimanim\n?hesi\n@imagas\n?wado\nAguy\n>uim\n?kamak\n=tikamay\n=wakia\n@oyik\n@umas\n?sijuf\n=yimonin\n<enokah\n=saya\n<iakan\n=esiak\n=gusta\n=hsuz\n=kasagihc\n=o\n=ukust\n<onadah\n=sio\n=tamay\n6kihsi\n;.adanihcu\n=gak\n=kihs\n=mijaw\n=tabust\n>ikawak\n=wazanak\n<igurust\n=hcionon\n=mon\n=ukah\n<nasukah\n<oanan\n=ton\n@akan\n<ukohak\n=stamok\n=zimana\n>us\n6niko\n:.ahan\n<marat\n=ijemuk\n=uru\n<nedak\n>zi\n=no\n<rahihsin\n>rih\n<wakihsi\n>niko\n<yehi\n<zonig\n;eosaru\n<seay\n;ihsagih\n<jomihs\n<kagihsi\n>not\n=ihsakot\n<maginuk\n>kihsug\n>maz\n=igo\n=otekat\n<nuga\n@noy\n;namoti\n=timoy\n=wonig\n<ijikan\n=k\n;ogan\n<jnan\n<tiadatik\n@imanim\n;ubotom\n<kusugakan\nEatik\nAimot\n<rabanoy\n?eah\n4yogan.*\n5p\n4zomim\n3bus\n3ca\n4mpopilol\n3d-2\n4a\n4e\n5tfarcdnah\n4neirflrig\n9yob\n5om\n4ooftac\n3ebok.*\n4damydaer\n4eweep\n4garotsarukas.10ksi.3s\nA20ksi.3s\n4ibmoz\n5m\n6.abot\n8kasustam\n9uzus\n8mahim\n:yemak\n;im\n9ihs\n8nawuk\n8wiem\n:k\n7ebani\n8ogawak\n8si\n:imanim\n7iarataw\n8gusim\n8hasa\n9ciakkoy\n8kamat\n:sosik\n:t\n9iat\n8raban\n7odat\n8hik\n8namuk\n9ihseru\n9odu\n:mok\n7ust\n4kilbew\n4lasrepus\n4mihe\n8.amahataway\n=iin\n<yustam\n;ijawu\n=imak\n:taki\n>man\n9ebot\n9ianoh\n:kasam\n:rabami\n9nania\n:egokamuk\n:oot\n9ojias\n:kihcu\n:nustam\n:uhcukokihs\n:yi\n<es\n9ukohik\n:zo\n4n\n5.arukas\n6lapo\n6nerukom\n7riheg\n6omomus\n6stnim\n6teniesa.resu\n6xob-liam\n6yrovi\n6zapot\n5amihs\n:.adamah\n=ho\n=usam\n<kustay\n<ma\n=ihsonihsin\nCko\n<wakih\n;enamihs\n<ustam\n;igaka\n=usay\n<konikak\n<mikih\n;nannu\n;omukay\n>zi\n@ihsagih\n@uko\n<nawust\n<tasim\n;ustog\n<yamat\n5nep\n4rotsnoihsaf\n4srev\n4tawi\n8.abahay\n:damay\n;on\n:koirom\n:tahonat\n<katnezukir\n;imus\n:wasijuf\n=uzim\n;ihs\n9ehonihci\n>n\n=uk\n:tawi\n9iaduf\n;murak\n;wak\n:hcusto\n;siamak\n=ukuzihs\n:joboj\n;uk\n:kamanah\n=uzuk\n<sagenak\n;esonihci\n:makatik\n;uziarih\n?wi\n9okayim\n:norih\n<t\n:tanufo\n9uhso\n5isarap\n5saman\n5tococ\n4ulbybab\n3gjw\n4l\n4olbanetah\n7looc\n3ho-hu\n4sulb\n3iadnes.*\n5zosbew\n4ced\n4gayim\n9.adukak\n;magoihs\n=kihs\n<ihsustam\nDihsagih\n<unawi\n;rawago\n<iho\n;tabihs\n=rum\n;wagano\n=kuruf\n<iat\n;yimot\n<ukaw\n:emot\n;nimes\n:ihsiorihs\n;kamonihsi\n=sawak\n>o\n;mak\n;rataw\n<omuram\n=tan\n:oaz\n;jagat\n;tasim\n<omamay\n:ufir\n;kirnasimanim\n<uhsakihcihs\n5ihcot\n:.agah\n>kihsa\n=ust\n<kom\n<mayo\n?usarak\n=unak\n<raboihsusan\n>watho\n=iho\n=ukas\n<takihsin\n=iay\n<wakonimak\n>zenakat\n<yimonustu\n=oihs\n;eiiju\n<kustomihs\n<nufawi\n;iakihci\n<getom\n=ihcot\n=on\n;okihsam\n=kin\n<nas\n<sioruk\n<tab\n;ubim\n<san\n4hcia\n8.adnah\n:ma\n<hakat\n=im\n<yuni\n;ihsibot\n>ust\n:rahat\n<tihs\n;ik\n;uihsagih\n<kawi\n:tihc\n;ok\n<yot\n:wakoyot\n<zani\n:yimonihci\n<rak\n9einak\n:kaoyot\n;usa\n:manokot\n:noyot\n9iagusak\n;kot\n;sia\n:eot\n:hasairawo\n;cugo\n;sahoyot\n<oyim\n:kamok\n<zako\n;ihssi\n:motay\n:rogamag\n9nanikeh\n<ok\n:ihssin\n9ogot\n:ihsin\n:jna\n:rihsnihs\n:suf\n:tes\n9ubo\n:raho\n:soyik\n;takihs\n:yrihc\n:zah\n6ok\n8.adusay\n:kadih\n:mayotom\n:rahim\n=usuy\n;umakan\n:sot\n=ihsin\n:wagatik\n=odoyin\n<kas\n=o\n9iesieg\n:hco\n=k\n:jamu\n:ka\n<sus\n;usto\n:magak\n<k\n:rahan\n9omukus\n:ni\n;ust\n>ihsagih\n:torum\n:yot\n=o\n9ukoknan\n:zimihsasot\n6ugamay\n<.amayukot\n?ihso\n>toyot\n=ebu\n>subat\n=igah\n>kesonomihs\n>nukawi\n>rakih\n=nanuhs\n=otagan\n=uba\n>foh\n>otim\n>stamaduk\n>uy\n5sanamay\n<.adihsoyijuf\n>mayabat\n>rahoneu\n?ustakihsin\n>wakayah\nAijuf\n@suran\n?ohs\n=egusok\n=iak\n>hcimakan\n?sanamay\n@od\n>kasarin\n?ufeuf\n@sto\n=okakanamay\n?ihcugawakijuf\n>nihso\n>tasimawakihci\n?ukoh\n>uhc\n=spla-imanim\n=ubnan\n?onim\n>fok\n>hsok\n>rust\n6ubon\n4ix\n4karabi\n:.abukust\n<gok\n<kan\n?ihcatih\n<masak\n>timo\n>wi\n=ihsak\n=ustomihs\n<ni\n<rahihcu\n>way\n=uagimusak\n>ihcust\n<tagamay\n?eman\n=oihcatih\n<wagarukas\n?o\n=os\n<yimoihcatih\n>rom\n;ebomot\n<dirot\n<not\n<tadomihs\n;iakas\n>ot\n=rao\n<esukihc\n<gahakat\n<hasa\n=catih\n<karabi\n>saguyr\n=ihsani\n=uy\n<ma\n<rukustamat\n;odnab\n<giad\n<him\n<kati\n<rihsijuf\n<soj\n<tasorihs\n=im\n<yihcay\n;ufius\n<kihsu\n<simak\n6sagan\n;.amabo\n>ihsust\n=natawak\n=rabamihs\n>umo\n?ustam\n=wijihc\n=yahasi\n<iakias\n=hies\n=kasagan\n>i\n=masah\n<neznu\n<obesas\n=darih\n=teso\n>og\n@imaknihs\n<ustigot\n?onihcuk\n?uf\n8wak.*\n6zayim\n;.abiihs\n=guyh\n=koebon\n>ustorom\n=mihsuk\n=remihsin\n>uatik\n=takatik\n?mim\n=wagatik\n@odak\n=ya\n<ebanakat\n=sakog\n<ihsayabok\n=kazakat\nAyim\n=manimawak\n>otinuk\n@nihs\n<nanihcin\n<ojik\n>onokayim\n=nibe\n>ust\n=tias\n<urahakat\n4rocep\n6moa\n9.adawot\n;turust\n;wasim\n:ehonihcah\nAihs\n>nas\n>og\n>ukor\n;sario\n:ianarih\n;ganayati\n;hsioruk\n;jehon\n;kasorih\n;makihsah\n;nawo\n;ramodakan\n<omoa\n:ognihs\n;kkat\n:uragust\n;stum\n6ttot\n:.arahawak\n=uotok\n<sakaw\n>sim\n;egok\n;irottot\n;nanihcin\n;oganoy\n<nih\n<tanimiakas\n;ubnan\n<zay\n=ihc\n4ukuf\n8.adeki\n:gurust\n:mabo\n<hakat\n=im\n<yustak\n:sakaw\n9eabas\n9iakas\n:ho\n:jiehie\n:ukuf\n9nezihce\n@imanim\n9ono\n3kcigid\n6ht\n6sevol\n4ee\n4limybab\n4nat\n5upatilol\n3leccabew.resu\n<sr\n5llarap\n4lik\n4oof\n4rigetuc\n3ma0\n4ef\n4sioge\n3naebyllej\n5ilognom\n6viv\n4iam\n4oolas\n6mflah\n5ruk\n5staw\n3oaic\n4c\n4diakkoh\n;.adeki\n=gakihset\n=hcebihs\n=kadih\n>ufib\n?narihs\n=mayiruk\n>hot\n>ihsorihatik\nAukuf\n>oras\n>usta\n=riba\nAka\n@o\n@uruf\n>ozo\n>ugakihsagih\n?oyot\n=sakim\n=tagikust\n?mun\n=wagakan\nBuf\nAnus\nDimak\n?karu\n@ihasa\nBsagih\nAkat\nAmak\n@omihs\n@um\n?zimawi\n>ine\n>oyk\n=yot\n<eamustam\n>nan\n=bakihs\n?yak\n>onoroh\n?to\n=ian\n=kihsam\n>ufoto\n=nakami\n=ppoko\nBihsin\n=sotihc\n=tad\n@okah\n=uonikat\n<iabib\n>mokamot\n>nakkaw\nAoroh\n@wi\n?eomak\n?ihsatu\n?okik\n?ustamoruk\nCsakan\n=eib\n=hcioy\n?ubmek\n@irihs\n>sase\n?ekka\n?oknar\n?uesom\n=jufirihsir\n=kamamihs\n>iat\n?n\n=matik\n>otoyot\n=oakihs\n?rihs\n=rahs\n?kihsi\n?mot\n>ihsaba\nAir\n>otarib\n<nahctuk\n>rorum\n>se\n>tokahs\n=uber\n<okayot\n=mire\n>ukay\n=naruf\nBimak\nEnim\n=orih\n=rihibo\n@suk\n>obah\n?hib\nAhsimak\n@sa\n?pnan\n?yan\n>umen\n=tasoyik\n>eko\n>ukoh\n<ubassa\n=kotnihs\n=massaw\n>uo\n=ppakiin\n?enioto\nAnuk\n?ip\n=rato\n=sakat\n>tebe\nAia\nBhs\nDa\nBrobon\nAme\nBom\nCtakan\nAnoh\nCtamah\nAomik\nBs\nBt\nAukir\nBppihc\nBst\n?onihsnihs\n?ufuras\n>uaru\n=yru\n@koh\n=zimihs\nCok\n5nu\n4g\n5iti\n5oyh\n8.abmat\n:dnas\n:gusak\n:kat\n;ooyot\n<y\n;uzarakat\n:mayasas\n;irah\n:wagani\n=okak\n<kihci\n>mak\n=oy\n:yihsa\n<monihsin\n9iasak\n:hsaka\n<iat\n=nawak\n:jawa\n>imanim\n;emih\n:kagoa\n<sagama\n=ukuf\n<wihsin\n;ihsog\n<m\n:mati\n:oia\n:rogimak\n9nannas\n:esnonihs\n9ogasa\n>kat\n:ka\n:nikat\n;o\n;ustat\n:rihsay\n:sihs\n:tomus\n:yas\n9ubay\n:gnihs\n4hih\n4konip\n4lbetah\n6s\n5ik\n4mol\n4nagan\n9.abukah\n;daw\n=yim\n<eki\n=u\n<ii\n;kasay\n>uki\n=zus\n<ihsoo\n<ousay\n;mayakat\n>ii\n<ihsukufosik\n=jii\n<ukihc\n;ni\n=hsetat\n<uzii\n;rah\n<ugot\n;saim\n;tagamay\n<oyim\n;wagakan\n?n\n>o\n=kustam\n=ziurak\n<onim\n@imanim\n<ukoo\n=s\n>omihs\n;yako\n=rih\n:eakas\n;nagamok\n;subo\n:igakat\n;hasa\n<ca\n>mo\n@nanihs\n=uonamay\n<sukagot\n;kakas\n=mimanim\n=to\n<iaatik\n>imanim\n<oa\n<uzihcom\n;makawak\n<ijuf\n<o\n=t\n;rato\n<ijoihs\n<omakat\n:nana\n;esnoawazon\n:ohukas\n;nagan\n=kan\n<ihc\n=muza\n<ustat\n;romok\n;sigan\n=k\n;tomustam\n:ukas\n<ohukihc\n;stamega\n4ob\n5m\n5pac\n4roppas.*\n4tomamuk\n;.agamay\n=rahihsin\n=sukama\nCimak\n=tamanim\n<enufim\n<ihcukik\n=kihsam\n>u\n=nugo\nAimanim\n=romakat\n<oara\n=rihsustay\n=sa\n=tamay\n>omamuk\n@us\n>u\n?koyg\n=yohc\n<usagan\n=zo\n6yk\n8.abmatoyk\n:kies\n;oemak\n;uzaw\n:mayihcukuf\n?sagih\n>muk\n:nihsamay\n:rawatiju\n:taway\n;ik\n9ebanat\n?oyk\n<ya\n:di\n:ni\n9iju\n:kazamayo\n:manim\n9natnan\n9ognatoyk\n:kum\n:mak\n:rihsamayimanim\n:ygakan\n;kakoagan\n=s\n;oj\n9uruziam\n:zayim\n;ik\n4ykot\n8.adihcam\n<mus\n;oyihc\n:katim\n;ihsustak\n:mat\n=uko\n<yarumihsagih\nEsum\n;ihsagoa\n>ika\n>o\n?t\n>uzuok\n<ren\n:rahonih\n<wasago\n;iadok\n;umah\n:ssuf\n:tik\n;o\n:waganihs\n=ode\n<kara\n=ihcat\n:yagates\n;ubihs\n9eamok\n:donih\n:mo\n;urukihsagih\n:soyik\n9ienagok\n:gani\n:hcada\n=tinuk\n;sabati\n:jnubukok\n;oihcah\n:manigus\n9ohuzim\n:jihcah\n:nakan\n;ih\n=sasum\n;urika\n:rugem\n:tamayihsagih\n<nim\n;iat\n;ok\n:uhc\n:yknub\n9ufohc\n:hcuf\n:kujnihs\n3paehc\n5rc\n4ohseht\n7iiawak\n7yub\n5lf\n5pevol\n6ydnac\n5rdkcab\n7niar\n3ratselttil\n4ednu\n6wohc\n5h\n5ilf\n5ppep\n7irts\n7u\n5taerg\n6tib\n4g\n5r\n4ks\n4o\n5on\n4ufekaf\n3sdom\n4ndym\n4pihc\n5oo\n4remagten\n4sikhcnerf\n4ubloohcs\n5ruci\n5srev\n3tacyssup\n5obgip\n4erces\n5vlev\n4hginyad\n4netnocresu\n4opsgolb\n4sidas\n4ub\n5ollihc\n3ufig\n7.adeki\n:ih\n9kimot\n9mayakat\n:ihsah\n9ne\n9rahagikes\n?makak\n=sak\n9tagamay\n=tik\n9wagibi\n<ustakan\n;karihs\nAihsagih\n8ekatim\n9uawak\n8igohakas\n9hcapna\n;uonaw\n9kago\n:es\n:ot\n9manuzim\n:ijat\n9nak\n9urat\n8nanig\n8odog\n9jug\n9makonim\n9nim\n9roy\n9sihcih\n8ufig\n9sotom\n:tamasak\n;oay\n4hc\n5suykatik.*\n4pup\n4stoknot\n4ynup\n3wgp\n4onsetihw\n3xirtam\n3yadynnus\n4dr\n4knarc\n4loh\n5rig\n4moolg\n4ob\n4ppih\n6olf\n4raidanetah\n5gna\n7uh\n4vaeh\n3zeej\n5lur\n3井福\n3京東\n3分大\n3取鳥\n3口山\n3城宮\n4茨\n3媛愛\n3山富\n4岡\n4歌和\n3岡福\n4静\n3島児鹿\n4広\n4徳\n4福\n3崎宮\n4長\n3川奈神\n4石\n4香\n3庫兵\n3形山\n3手岩\n3木栃\n3本熊\n3根島\n3梨山\n3森青\n3潟新\n3玉埼\n3田秋\n3知愛\n4高\n3縄沖\n3良奈\n3葉千\n3賀佐\n4滋\n3道海北\n3都京\n3重三\n3野長\n3阜岐\n3阪大\n3馬群\n1k.art\n3gro\n3moc\n3per\n3ude\n3vog\n1m.uj\n2ac.fme.ta\n1n.*\n1ohs.enilnoysrab\n6rawpohs\n6sab\n5xilpoh\n5ysrab\n2t.ldaw.*\n5ldtn\n4snd-won\n1pa.0mroftalp\n4arusah\n5ted\n4bew\n5sc\n7.weiverp\n4detsoh.*\n4eerf-korgn\n5gatskrelc\n5kalfwons.*\n>kniletavirp.*\n5lbatpada\n5nilnigol\n9okoob\n5tupmocegde\n4hdw\n4ilressem\n4knalfhtron.*\n5orgn\n5relc\n4lecrev\n6napysae\n4maerdepyt\n4naecolatigidno\n5ur.*\n6spu.*\n4opxe\n8.gnigats\n4poon\n4rcne\n5emarf\n6poleved.*\n5ubaez\n4sjasudem\n5serpirots\n4tayn\n5egeb.*\n5ibelet\n6lmaerts\n7per\n:.di\n5luavreve.yaler\n5xenw\n4wolfrettulf\n4yfilten\n6ten\n1uorg.esruocsid\n0qi.gro\n3lim\n3moc\n3ten\n3ude\n3vog\n0ra.acisum\n4sanes\n3bog\n3gro\n3lautum\n4im\n3moc\n6.topsgolb\n3pooc\n3rut\n3teb\n5n\n4ni\n3ude\n3vog\n1b.21g\n3abacoros\n6iuc\n5itiruc\n4cnogoas\n4dicerapa\n4gniram\n4inaiog\n5ramatnas\n4nerom\n5irdnol\n4op\n4pacam\n5irolf\n5maj\n7s\n4rief\n4tsivaob\n3b\n4aj\n4ib\n4mi\n4sb\n3cba\n4er\n5t\n4js\n4sp\n4t\n5e\n3dem\n4mb\n4nf\n5i\n4rt\n3ednarganipmac\n4ficer\n4ht\n4llivnioj\n4rdnaotnas\n3fdj\n4ed\n4gg\n4ne\n5i\n3gel\n6.ab\n8m\n8p\n7bp\n7ca\n8s\n7ec\n8p\n8s\n7fd\n7gm\n7ip\n7jr\n7la\n7ma\n7nr\n7og\n8r\n8t\n7pa\n8s\n7rp\n8r\n7se\n8m\n8r\n7tm\n5s\n4ls\n5z\n4nc\n5e\n5o\n4ol\n6b\n6f\n6v\n4pp\n4ro\n3hvp\n3idu\n4kiw\n4nana\n4oretin\n4rc\n5eurab\n4sp\n4te\n4xat\n3latan\n6rof\n4el\n4im\n4sq\n3ma\n4da\n4egatnoc\n5leb\n4f\n4ic\n4oc\n6.etiselpmis\n7topsgolb\n5n.*\n3nce\n3oaliel\n5riebir\n4ce\n5narboir\n5saso\n4do\n5ranreboas\n4eg\n5t\n4ib\n5dar\n5ecam\n5r\n4rp\n4ta\n5erpoir\n3per\n4m\n5e\n5t\n4ooc\n4pa\n4se\n3qra\n3raf\n4ga\n4odavlas\n5j\n4tn\n4ut\n3saixac\n5mlap\n5nipmac\n4ed\n4uanam\n5j\n5m\n3tam\n4eb\n5d\n5n\n5v\n4nc\n4of\n5n\n4ra\n4sf\n3ucaug9\n4de\n4ja\n4rg\n3vda\n4ed\n4og\n6.ab\n8m\n8p\n7bp\n7ca\n8s\n7ec\n8p\n8s\n7fd\n7gm\n7ip\n7jr\n7la\n7ma\n7nr\n7og\n8r\n8t\n7pa\n8s\n7rp\n8r\n7se\n8m\n8r\n7tm\n4rs\n4t\n3xiv\n3zhb\n4ls\n4oc\n5f\n1c.as\n3ca\n3de\n3if\n3oc\n4g\n3ro\n1e.*\n1f.aterg\n3bew-no\n6etis321\n3drp\n3ecitsuj-reissiuh\n5narf-ne-setsitned-sneigrurihc\n4lipuog\n4rianiretev\n3hny\n3icc\n4rgabmahc\n3moc\n5n\n4t\n3neicamrahp\n4icedem\n3ossa\n3pohsdaerpsym\n3selbatpmoc-strepxe\n5riaton\n5tsitned-sneigrurihc\n5uova\n4o-xbf\n7obeerf\n5xbf\n6obeerf\n3tacova\n4oor-ne\n5psgolb\n4rop\n7orea\n3vuog\n3xobided\n1g.etiselpmis\n3gro\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n3ysrab\n1h.eerf\n4man\n3moc\n5rf\n3topsgolb\n3yldnerb.pohs\n3zi\n1i.ca\n3di\n3egdenavra\n3gro\n3hcs\n3oc\n3ten\n3vog\n3ناريا\n6یا\n1k.ca\n4s\n3en\n4p\n4r\n3gk\n3iggnoeyg\n3kubgnoeyg\n8uhc\n6noej\n3lim\n4uoes\n3mangnoeyg\n8uhc\n6noej\n3naslu\n6ub\n4oehcni\n6jead\n5wgnag\n3oc\n4g\n3ro\n3se\n4h\n4m\n3topsgolb\n3ugead\n4jej\n5gnawg\n1l.gro\n3moc\n3ten\n3ude\n3vog\n1m.vog\n1n.gro\n3moc\n3ofni\n3ten\n3ude\n3vog\n3zib\n1p.alsi\n3ca\n3eman\n3forp\n3gro\n3moc\n3ofni\n4rp\n3ten\n4se\n3ude\n3vog\n3zib\n1t.21k\n3bew\n3cn\n5.vog\n3eman\n3gro\n3kst\n3leb\n5t\n4im\n4op\n3moc\n6.topsgolb\n3neg\n3ofni\n3pek\n3rd\n3sbb\n3ten\n3ude\n3va\n4og\n4t\n3zib\n0sa.vog\n1b.ew\n3gro\n3moc\n3ten\n3ude\n3vog\n1e.bewim321\n4og\n3gro\n3moc\n6.topsgolb\n5n\n3pohsdaerpsym\n3ude\n2civres.enilnigol\n2doc.owo.*\n2mag.yelp\n7zeehs\n2rutcip.7331\n1i.topsgolb\n1kcor.ecapsbew\n6snddym\n6tikcats\n6ytic-amil\n1l.ca\n4s\n3gro\n3oc\n4fni\n3ten\n3ude\n3vog\n3zib\n1m.bal\n3etisinim\n3gro\n3moc\n3ten\n3ude\n3vog\n2etsys.tniopthgink\n1noitulos.rehid\n1otohp.remarf\n1p.ces\n3gro\n3moc\n3olp\n3ten\n3ude\n3vog\n1r.au\n3ca\n3gro\n3ni\n3oc\n3topsgolb\n3ude\n3vog\n3xo\n3yldnerb.pohs\n4srab\n2edliub.etisduolc\n1s.em\n3gro\n3hcs\n3moc\n3oc\n3ten\n3ude\n3vog\n3zib\n2enisub.oc\n1tneve.nibook\n7oc\n1u.ac\n5.21k\n6bil\n6cc\n4g\n5.21k\n6bil\n6cc\n4i\n5.21k\n6bil\n6cc\n4l\n5.21k\n6bil\n6cc\n4m\n5.21k\n9.hcorap\n:rthc\n:tvp\n6bil\n6cc\n4p\n5.21k\n6bil\n6cc\n4si\n4v\n5.21k\n6bil\n6cc\n4w\n5.21k\n6bil\n6cc\n3cd\n5.21k\n6bil\n6cc\n4n\n5.21k\n6bil\n6cc\n4s\n5.21k\n6bil\n6cc\n3def\n5lacsne.xhp\n4i\n5.21k\n6bil\n6cc\n4m\n5.21k\n6bil\n6cc\n4n\n5.bil\n6cc\n4s\n5.bil\n6cc\n4uolcrim\n5rd\n3ed\n5.bil\n6cc\n4las-4-dnal\n:ffuts\n4m\n5.21k\n6bil\n6cc\n5anrevres\n4n\n5.21k\n6bil\n6cc\n3hn\n5.21k\n6bil\n6cc\n4o\n5.21k\n6bil\n6cc\n3ih\n5.bil\n6cc\n4m\n5.21k\n6bil\n6cc\n7et\n6goc\n6neg\n7otae\n6robra-nna\n6sum\n6tsd\n6wanethsaw\n4nd\n4r\n5.bil\n6cc\n4v\n5.21k\n6bil\n6cc\n4w\n5.21k\n6bil\n6cc\n3jn\n5.21k\n6bil\n6cc\n3ka\n5.21k\n6bil\n6cc\n4o\n5.21k\n6bil\n6cc\n3la\n5.21k\n6bil\n6cc\n4f\n5.21k\n6bil\n6cc\n4i\n5.21k\n6bil\n6cc\n3mn\n5.21k\n6bil\n6cc\n3nafflog\n4i\n5.21k\n6bil\n6cc\n4m\n5.21k\n6bil\n6cc\n4sn\n4t\n5.21k\n6bil\n6cc\n3oc\n5.21k\n6bil\n6cc\n4gn\n4m\n5.21k\n6bil\n6cc\n4ttniop\n3pion\n4rettalp\n3ra\n5.21k\n6bil\n6cc\n4o\n5.21k\n6bil\n6cc\n4p\n5.21k\n6bil\n6cc\n3sa\n5.21k\n6bil\n6cc\n4dik\n4k\n5.21k\n6bil\n6cc\n4m\n5.21k\n6bil\n6cc\n4nddeerf\n6uolc\n3tc\n5.21k\n6bil\n6cc\n4m\n5.21k\n6bil\n6cc\n4sohoileh\n4u\n5.21k\n6bil\n6cc\n4v\n5.21k\n6bil\n6cc\n3ug\n5.21k\n6bil\n6cc\n3vn\n5.21k\n6bil\n6cc\n4rs\n6.hg\n7lg\n4w\n5.cc\n3xt\n5.21k\n6bil\n6cc\n3yb-si\n4k\n5.21k\n6bil\n6cc\n4n\n5.21k\n6bil\n6cc\n4w\n5.21k\n6bil\n6cc\n3za\n5.21k\n6bil\n6cc\n2e.ytrap.resu\n1w.66duolc\n3gro\n3moc\n3rosivda.*\n3sndnyd\n4tepym\n3ten\n3ude\n3vog\n2a.rekamegas.1-htron-ue.koobeton\nIoiduts\nBuos-em.koobeton\nIoiduts\nFfa.koobeton\nIoiduts\nFpa.gnilebal\nIkoobeton\nIoiduts\nFue.koobeton\nIoiduts\n@lartnec-ac.gnilebal\nKkoobeton\nKoiduts\nKspif-koobeton\nHem.koobeton\nKoiduts\nHli.koobeton\nKoiduts\nHue.gnilebal\nKkoobeton\nKoiduts\n@tsae-as.koobeton\nHoiduts\nEpa.koobeton\nHoiduts\nEsu.gnilebal\nHkoobeton\nHoiduts\nHspif-koobeton\nEvog-su.koobeton\nLoiduts\nLspif-koobeton\nQoiduts\nDhtron-pa.gnilebal\nMkoobeton\nMoiduts\nFuos-pa.gnilebal\nMkoobeton\nMoiduts\nBew-ac.koobeton\nHspif-koobeton\nEsu.koobeton\nHoiduts\nHspif-koobeton\nEue.gnilebal\nHkoobeton\nHoiduts\nEvog-su.koobeton\nLoiduts\nLspif-koobeton\nQoiduts\n>2-htuos-pa.koobeton\nFue.koobeton\nIoiduts\n@lartnec-ue.koobeton\n@tsae-su.gnilebal\nHkoobeton\nHoiduts\nHspif-koobeton\nDhtron-pa.gnilebal\nMkoobeton\nMoiduts\nFuos-pa.gnilebal\nMkoobeton\nMoiduts\nBew-su.gnilebal\nHkoobeton\nHoiduts\nHspif-koobeton\nEue.gnilebal\nHkoobeton\nHoiduts\n>3-tsaehtron-pa.koobeton\nMoiduts\nFuos-pa.koobeton\nMoiduts\nBew-ue.koobeton\nHoiduts\n>4-tsaehtuos-pa.koobeton\n>stnemirepxe.*\n4tsoper.etavirp.*\n2en.elbaeciton\n0ta.amil4\n3ca\n5.hts\n3etiesbew321\n3gniliamerutuf\n6tsoherutuf\n3oc\n5.topsgolb\n4fni\n7stro.nednuk.*\n<xe.*\n3ph21\n4ohsdaerpsym\n3reuefknuf.neiw\n4o\n3smcerutuf.*\n=ni.*\n=xe.*\n3vg\n4irp\n3xi2\n3ytic-amil\n3zib\n1b.gro\n3moc\n3ten\n3ude\n3vog\n1cerid.p2pbil\n1e.eman\n3gro\n3moc\n3ofni\n3ten\n3ude\n3vog\n3zib\n2n.1dna1-sppa\n45inu\n46vnyd\n477ndc.r\n5erauqs\n4al-morf\n6moob\n5minifed\n5remacytirucesym\n5tadsyawla\n5z\n4bboi\n5ewdarym\n5g\n5lyltsaf\n<.pam\n4cimanyd-snd\n7onotpyrc.*\n6nagro-gnitae\n6tats-oieboda\n5paidemym\n4decalpb\n6ziamaka\n5feruza\n5hiamaka\n5irgevissam.saap.1-gs\nGnol\nGrf\nGyn\nE2-nol\nGyn\n5nab-eht-ni\n5uolc-snd\n9ehtgnituor\n9ftc\n9meaeboda\n9nievas.cdi-etsedron\nAitsalej\n9xednay\n?.egarots\nAtisbew\n4ecnarusnihtlaehezitavirp\n6rofelacs.j\n5gdeeruza\n8iamaka\n5ht-no-eciffo\n5lacsnoom\n6ibom-eruza\n5mantenym.ns\n6ecnuob\n6itnuroieboda\n6ohtanyd\n6tcerider\n5nilno-evreser\n6ozdop\n5ralfduolc\n>.ndc\n6ehurht\n5s\n6abapus\n5tis-repparcs\n7usegde\n5zamaym\n8kcar\n4faeletis\n5crs.cos\n9resu\n5ehc-a-si\n5fgg\n4gnigats-deziamaka\n=hiamaka\n<egdeiamaka\n=tiusegde\n<iamaka\n<nigiroiamaka\n<yekegde\n7reesnes\n7sirkcilc\n5olbevres\n4hvo.gnitsoh.*\n8saapbew.*\n4iamaka\n5pa-eruza\n4kcatsvano\n5eeg-a-si\n:si\n5u\n4labolgeralfduolc.ndc\n6colottad\n5iamwt\n5meteh\n5sd-ni\n6s-77ndc\n4macasac\n7ih\n5urofniem\n4nafagp\n7lhn\n6ibed\n7llerk\n5ceralfduolc.ndc\n5dcduabkcalb\n5i\n6giroiamaka\n5o-drowyek\n7evil\n7revres\n5pv-ni\n4oc-morf\n5duppa\n5jodsnd\n5lefam\n5rp-ytinummoc\n5ttadym\n4pi-etsef\n7on\n7sndd\n6emoh\n6fles\n6nwo\n5j\n5mac-dnab-ta\n5o-oidar-mah\n6hbew\n7sdaerpsym\n5paduolc\n7egde\n5tfemoh\n8vres\n5usnd\n4reganamciffart\n6tsulcyduolc\n6vres-xnk\n5vdslennahc\n?.u\n4sailanyd\n9snd\n6nymsd\n5bbevres\n5dylimaf\n5egde-ndc\n6rauqs\n6suohsyub\n6tisbeweruza\n7ys\n5kekokohcs\n5nd-won\n7aka\n7d\n7golb\n7npv\n6oitcnufduolc\n5ppacitatseruza\nC.1\nD2\nEsutsae\nIew\nD3\nD4\nD5\nD6\nD7\nDaisatsae\nDeporuetsew\nDsulartnec\n5sa-skcik\n6ecca-citats\n:duolc\n5t\n6.c.*\n5wodniw.eroc.bolb\n<subecivres\n4tadies\n5ceffeym\n7jorprot\n>.segap\n7lespohs\n5enretnifodne\n6smem\n5farcenimevres\n5i-ekorb\n7seod\n8lles\n8teg\n5nessidym\n7tnocresuv\n6orfduolc\n5reclacol\n8tsohlacol\n5sacynaeralfduolc.ndc\n6ixetnod\n6oh-spv\n<.citsalej.cir\nFlta\nFsjn\n8gnik\n4uh\n5nyd\n5r\n4ved-anafarg\n8naissalta.dorp.ndc\n4xinuemoh\n5spym\n5tsale.1ots-slj\n;2ots-slj\n;3ots-slj\n5unilemoh\n4yawetag-llawerif\n5ekegde\n5ffijduolc\n>.ed-1arf\n?su-1tsew\n5ltsaf.dorp.a\n@labolg\n;lss.a\n?b\n?labolg\n;pam\n;slteerf\n5n-morf\n6ofipi\n5srab\n4za-morf\n5tirfym\n1g.bog\n3dni\n3gro\n3lim\n3moc\n3ten\n3ude\n1h.dem\n3gro\n3ler\n4op\n3moc\n4rif\n3ofni\n4rp\n4srep\n5sa\n3pohs\n5oc\n3ten\n4luda\n4r\n5a\n3ude\n3vuog\n1i.aat\n4b\n4c\n5cul\n4dv\n4iblo-oipmet\n8oipmet\n5cserb\n5drabmol\n5ggof\n6urep\n5lgup\n6icis\n7me-oigger\n9oigger\n6uig-aizenev-iluirf\nAiluirf\n:ev-iluirf\n<iluirf\n:v-iluirf\n;iluirf\n9aizenev-iluirf\n@iluirf\n9ev-iluirf\n;iluirf\n9v-iluirf\n:iluirf\n5nabrev\n7cul\n7pmac\n7tac\n6idras\n6obrac-saiselgi\n;saiselgi\n6resi\n5otsip\n5rbalac\n;-oigger\n;oigger\n7mu\n6dna-attelrab-inart\n:inart-attelrab\n9attelrabinart\n9inartattelrab\n9ssela\n6epmi\n6ugil\n5tnelav-obiv\n;obiv\n5vap\n5zenev\n7ps-al\n9al\n6irog\n4liuqa\n9l\n5leib\n4mor\n5rap\n4n\n5acsot\n5edom\n6is\n6sec-ilrof\n:ìlrof\n9ilrof\n9ìlrof\n5gamor-ailime\n:ailime\n6edras\n6olob\n5issem\n6tal\n5ne\n7var\n5ocna\n6merc\n6rev\n6vas\n4oneg\n4p\n4r\n5acsep\n6rrac-assam\n:assam\n8ef\n6von\n5etam\n5tsailgo\n<-lled\n<lled\n4s\n5ip\n5sam-ararrac\n8ararrac\n5ucaris\n6gar\n4t\n5acilisab\n6recam\n5resac\n5soa\n8-d-ellav\n;lav\n:ellav\n:lav\n9ellav\n8d-ellav\n:lav\n9ellav\n9lav\n8ellav\n5telrab-airdna-inart\n<inart-airdna\n;airdnainart\n;inartairdna\n7ssinatlac\n4udap\n4v\n5odap\n6neg\n6tnam\n4znairb-alled-e-aznom\n<znom\n:alledeaznom\n;znom\n:eaznom\n6ecaip\n8iv\n7soc\n7top\n6om\n3b-23\n546\n561\n4c\n4m\n5u\n4v\n3cf\n4is\n4l\n4m\n4p\n4r\n4v\n3dp\n4u\n5olcnys\n3ec\n5cel\n5inev\n5nerolf\n4f\n4g\n5apemoh321\n5ida-a-onitnert\n:onitnert\n9otla\n=-onitnert\n=onitnert\n8a-onitnert\n9onitnert\n8otla\n<-onazlob\n?itnert\n<onitnert\n4hcram\n4l\n4m\n5or\n4nidu\n5onedrop\n7isorf\n6torc\n4p\n4r\n4serav\n5ilom\n4t\n5nomeip\n5seirt\n6oa\n8-d-eellav\n<éllav\n9eellav\n:éllav\n8deellav\n:éllav\n8eellav\n9éllav\n4v\n4znerif\n3ga\n4b\n4f\n4il\n4o\n4p\n4r\n4up\n4vf\n3hc\n3ib\n4c\n4dol\n4f\n4l\n5lecrev\n5opan\n5rof-anesec\n8anesec\n4m\n4napart\n6rt-attelrab-airdna\n8attelrabairdna\n5imir\n5ret\n4p\n4r\n5ab\n6ilgac\n6ssas\n4s\n5idnirb\n4teihc\n7r\n5sa\n4v\n3la\n5c\n4b\n4c\n4om\n5rit-deus-nitnert\n>onitnert\n=nitnert\n=onitnert\n:us-nitnert\n=onitnert\n<nitnert\n<onitnert\n:üs-nitnert\n=onitnert\n<nitnert\n<onitnert\n9s-onitnert\n:onitnert\n8deus\n<-naslab\nAub\n>ezob\n>itnert\n=onitnert\n<nitnert\n<onitnert\n9us-naslab\n@ub\n=ezob\n=itnert\n<onitnert\n;nitnert\n;onitnert\n9üs\n;-naslab\n@ub\n=ezob\n=itnert\n<onitnert\n;nitnert\n;onitnert\n8s-onitnert\n9onitnert\n3mac\n4f\n4i\n4ol\n4r\n3na\n5lim\n5slab\n7ub\n4b\n4c\n4e\n5en.cj\n5v\n5zob\n4irut\n4m\n5p\n4p\n4r\n4t\n3oa\n5v\n4b\n5retiv\n4c\n5cel\n4enuc\n4g\n5ivor\n4idem-onadipmac\n8onadipmac\n5pmet-aiblo\n9aiblo\n5rdnos\n5zal\n4l\n4m\n5agreb\n6ret\n5oc\n5ref\n7lap\n4n\n5adipmac-oidem\n<oidem\n6lim\n6tsiro\n6zlob\n5ecip-ilocsa\n9ilocsa\n5ibru-orasep\n9orasep\n6lleva\n6rot\n6tnert\n5relas\n6ovil\n5ulleb\n4p\n4r\n5asep-onibru\n9onibru\n6znatac\n5oun\n4s\n5ivert\n5sabopmac\n4t\n5arp\n5enev\n6ssorg\n5narat\n6egirga\n7rt\n7veneb\n4zzera\n6urba\n3pa\n4ohsdaerpsym\n4s\n4t\n3qa\n3ra\n5m\n5s\n4b\n5a\n4c\n4f\n4g\n4k\n4me\n4o\n4p\n4s\n4t\n4v\n3sab\n5iselgi-ainobrac\n;ainobrac\n4b\n4c\n4elpan\n4i\n4m\n4ot\n5xbi\n6obdaili\n4rahc21\n4s\n4t\n4v\n3ta\n4b\n4c\n4l\n4m\n4nomdeip\n4o\n5psgolb\n4p\n4v\n3ude\n4l\n4n\n4p\n3va\n4og\n4p\n4s\n4t\n4v\n3ydrabmol\n4ellav-atsoa\n9atsoa\n4licis\n4nacsut\n3zal\n4b\n4c\n4p\n3ìlrof-anesec\n8anesec\n1l.topsgolb\n3vog\n1m.gro\n3moc\n6.topsgolb\n3ten\n3ude\n1nemeganam.retuor\n2i.ue\n1ocs.vog\n8.ecivres\n1p.bewanigap321\n3emon\n3gro\n3lbup\n3moc\n3ten\n4ni\n4opsgolb\n3ude\n3vog\n1roppus.ysrab\n1s.adaxiabme\n4rarik\n3emotoas\n4picnirp\n4rots\n3gro\n3lim\n3moc\n3oc\n4dalusnoc\n4hoileh\n6n\n3ten\n3ude\n2oh.2pw\n5duolcrim\n5elej\n6tiseerf\n5flah\n5lenapysae\n6rupmet\n5spvtsaf\n6seccaduolc\n5tsafym\n5vedumpw\n1t.eman\n3gro\n3lim\n3moc\n3oc\n4fni\n4rp\n3ten\n3ude\n3vog\n3zib\n1y.gro\n0ua.as\n4w\n3civ\n3di\n4lq\n3fnoc\n3gro\n3moc\n6.pohsdaerpsym\n7stelduolc.lem\n7topsgolb\n3nsa\n3sat\n3tca\n4en\n4n\n3ude\n6.as\n8w\n7cilohtac\n9v\n7dlq\n7sat\n7tca\n8n\n7wsn\n:.sloohcs\n3vog\n6.as\n8w\n7civ\n7dlq\n7sat\n3wsn\n3zo\n1c.bog\n3fni\n3gro\n3moc\n3tan\n4en\n3ude\n1de.tir.segap-tig\n1e.lrusnart.*\n3noitatsksid\n3odagod.citsalej\n3sndps\n6uolc\n4ppatikria\n3ysrab\n1g.bew\n3gro\n3maug\n4oc\n3ofni\n3ten\n3ude\n3vog\n1h.0002\n3acitore\n4idem\n4kitore\n3edszot\n3gro\n3ilus\n3letoh\n3malker\n4lif\n4t\n4urof\n3naltagni\n3oc\n4ediv\n4fni\n4levynok\n4nisac\n3pohs\n3rarga\n3sakal\n5zatu\n4emag\n4wen\n3tlob\n4opsgolb\n4rops\n3virp\n3xes\n5zs\n3ytic\n3zsagoj\n1l.etisbew321\n3topsgolb\n1m.ca\n3gro\n3moc\n3oc\n3ro\n3ten\n3vog\n1n.duolcesirpretne\n3eniesrem\n6m\n3tenkcahs\n2em.enilnoysrab\n5ysrab\n1r.3kl\n3aikymlak\n5rikhsab\n5vodrom\n4yegyda\n3bps\n3ca\n3duolcrim\n3eniram\n4rpcm\n3gbc\n4ro\n3ianatsuk\n3kihclan\n4sm\n5rogitayp\n3liamdlc.bh\n5m\n3moc\n3natsegad\n3onijym\n9.gnidnal.*\n=tsoh.*\n:murtceps.*\n:spv.*\n3pp\n3rib\n5dcm\n8.spv\n6orue\n5midalv\n3sar\n4itym\n3ten\n4ni\n4opsgolb\n4set\n3u4an\n4de\n3vog\n5n\n3ynzorg\n3zakvakidalv\n1s.adgolov\n5nagarak\n4gulak\n4igroeg\n5kymlak\n5lerak\n5nemra\n5rikhsab\n5ssakahk\n5vodrom\n5zahkba\n4lut\n4rahkub\n4vut\n4yegyda\n4znep\n3bps\n3dabaghsa\n5rgonilest\n3gunel\n3ianatsuk\n4hcos\n4ovan\n4ttailgot\n3kalhsygnam\n4ihclan\n4slegnahkra\n5m\n5namrum\n7yrb\n6ibuytka\n7nbo\n5tiort\n5vorkop\n3locarak\n4ybmaj\n3nagruk\n5jiabreza\n5tsegad\n7hkazak-htron\n>tsae\n3ovonavi\n3radonsark\n4imidalv\n3tenxe\n4nekhsat\n7mihc\n3vohsalab\n5n\n3ynzorg\n3zakvakidalv\n4emret\n1v.gro\n3moc\n3ten\n3ude\n0vc.di\n3emon\n3gro\n3lbup\n3moc\n3ten\n4ni\n4opsgolb\n3ude\n1ed.2r\n4a-si\n6ton-si\n5ted\n4doog-a-si\n4eerf-korgn\n5gatsgts.*\n9lcl.*\n5nilnigol\n5rahbew.*\n4gnigats-oned\n5ts.*\n4hcetaidem\n4kcatslluf-a-si\n5orgn\n4lcl.*\n5ecrev\n6nap\n5ooc-si\n4mrc.aw.*\n8bw.*\n8cw.*\n8d.*\n9w.*\n8ew.*\n8fw.*\n8w.*\n4nsrh\n4oned\n4ppa-rettalp\n4reyalplacol\n4segap\n5rahc21\n6ekrow\n7niatnocnur\n4tilper\n:.arik\n;deer\n<i\n<racip\n;ekip\n<saelererp\n;frow\n;gnigats\n;kcops\n<rik\n;labolg\n;mik\n;odo\n<ksis\n;rehcra\n=kcah\n?ut\n>ir\n;senob\n<irap\n<maet\n;tiprat\n;ulus\n;yawenaj\n<elsew\n<ranac\n6mx\n5luavreve.yaler\n5reclacol.resu.*\n4vresi\n6uc\n4weiverpbuhtig\n4xdom\n4yawetag.*\n5lf\n5srab\n1l.di\n3fnoc\n3gro\n3lim\n3moc\n3nsa\n3ten\n3ude\n3vog\n1m.eman\n3gro\n3lim\n3moc\n4uesum\n3ofni\n4rea\n5p\n3pooc\n3ten\n4ni\n3ude\n3vog\n3zib\n1s.bog\n3der\n3gro\n3moc\n3ude\n1t.arukas\n3bew-eht-no\n3morf\n3naht-esrow\n8retteb\n3sndnyd\n0wa.moc\n1b.gro\n3oc\n1c.gro\n3moc\n3ten\n3ude\n1k.bme\n3dni\n3gro\n3moc\n3ten\n3ude\n3vog\n1m.ca\n3gro\n3moc\n3oc\n3pooc\n3ten\n4ni\n3ude\n3vog\n3zib\n1p.344x\n3de\n3oc\n4g\n3ro\n3snduolc\n3ualeb\n1r.ca\n3gro\n3lim\n3oc\n3pooc\n3ten\n3vog\n1t.bulc\n3emag\n3gro\n3lim\n4ru\n3moc\n6.reliamym\n3sndym\n3ten\n4opsgolb\n3ude\n3vdi\n4og\n3zibe\n3業商\n3織組\n3路網\n1z.ca\n3gro\n3lim\n3oc\n3vog\n0xc.dehcraeser\n3hta\n3ofni\n3sezziuq\n4lennuf\n4nduolc\n4rotaluclac\n4tnemssessa\n5set\n3vog\n3wonyap\n1m.bog\n3gro\n3moc\n3ten\n4opsgolb\n3ude\n1s.vog\n0yadot.emyfilauqerp\n2g.segap\n1b.fo\n3hcetaidem\n3lim\n3moc\n6.topsgolb\n3vog\n1c.ca\n3dtl\n3gro\n3lim\n3moc\n6.ecrofelacs.j\n7topsgolb\n4t\n3orp\n3segolke\n4serp\n3ten\n3vog\n3zib\n1g.gro\n3moc\n3oc\n3ten\n3ude\n3vog\n2olonhcet.oc\n1k.gro\n3moc\n3ten\n3ude\n1l.clp\n3dem\n4i\n3gro\n3hcs\n3moc\n3ten\n3ude\n3vog\n1m.eman\n3gro\n3lim\n3moc\n3ten\n4opsgolb\n3ude\n3vog\n3zib\n2edaca.laiciffo\n1p.gro\n3lim\n3moc\n3pooc\n3ten\n3ude\n3vog\n1s.gro\n3lim\n3moc\n3ten\n3ude\n3vog\n1tinummoc.bdnevar\n:gon\n:murofym\n1u.bug\n3gro\n3lim\n3moc\n6.topsgolb\n3ten\n3ude\n0za.eman\n3gro\n3lim\n3moc\n3ofni\n4rp\n3pp\n3ten\n4ni\n3ude\n3vog\n3zib\n1b.az\n3gro\n3jsg\n3moc\n3oc\n3sndym\n3ten\n3ude\n3vog\n1c.4e\n39yxorptnetnoc.csr\n3inum.duolc.rsu\n>tlf\n3mlaer\n4urtnecatem.duolc.*\n?motsuc\n3oc\n3topsgolb\n1d.cos\n3gro\n3lop\n3moc\n4t\n3ossa\n3ten\n4ra\n3ude\n3vog\n1ib.duolcsd\n4eht-rof\n5mos-rof\n5rom-rof\n4izoj\n4liartevitca\n4nafamm\n4pi-duolc\n7on\n6fles\n5ohbew\n5tfym\n4retteb-rof\n4sndnyd\n7uolc\n4xro\n1k.duolcj\n3gro\n3lim\n3moc\n3ten\n3ude\n3vog\n1m.ca\n3gro\n3lim\n3oc\n3ten\n3ude\n3vda\n4og\n1n.ca\n3gro\n3htlaeh\n3irc\n5oam\n6ām\n4wi\n6k\n3keeg\n3lim\n4oohcs\n3neg\n3oc\n5.topsgolb\n3snduolc\n3ten\n4nemailrap\n4vog\n1s.ca\n3gro\n3oc\n1t.ca\n4s\n3em\n4n\n3ibom\n3letoh\n4im\n3oc\n4fni\n4g\n3ro\n3vt\n1u.gro\n3moc\n3oc\n3ten\n1yx.tibelet.*\n0брс.гро\n4до\n4ка\n4рбо\n5п\n6у\n0сур.арамас\n4бпс\n4гро\n4зиб\n4ичос\n4ксм\n4мок\n5ырк\n4рим\n4я\n0לארשי.בושי\n6הימדקא\n6להצ\n7שממ\n0ยทไ.จิกรุธ\n4ต็นเ\n4รก์คงอ\n5าหท\n4ลาบฐัร\n4าษกึศ\n0港香.人個\n3司公\n3府政\n3絡網\n3織組\n3育教';

/** PSL 例外规则（okhttp 把 '!' 去掉单独存；命中且存在通配匹配时优先） */
const PSL_EXCEPTION_LIST: string = 'city.kawasaki.jp\ncity.kitakyushu.jp\ncity.kobe.jp\ncity.nagoya.jp\ncity.sapporo.jp\ncity.sendai.jp\ncity.yokohama.jp\nwww.ck';

let pslRulesCache: Set<string> | null = null;
let pslExceptionsCache: Set<string> | null = null;

function reverseText(value: string): string {
  let out: string = '';
  for (let i: number = value.length - 1; i >= 0; i--) {
    out += value.charAt(i);
  }
  return out;
}

function pslRules(): Set<string> {
  if (pslRulesCache !== null) {
    return pslRulesCache;
  }
  const rules: Set<string> = new Set<string>();
  const lines: string[] = PSL_RULES_TABLE.split('\n');
  let previousReversed: string = '';
  for (let i: number = 0; i < lines.length; i++) {
    const line: string = lines[i];
    if (line.length === 0) {
      continue;
    }
    const prefixLength: number = line.charCodeAt(0) - 0x30;
    const reversed: string = previousReversed.substring(0, prefixLength) + line.substring(1);
    rules.add(reverseText(reversed));
    previousReversed = reversed;
  }
  pslRulesCache = rules;
  return rules;
}

function pslExceptions(): Set<string> {
  if (pslExceptionsCache !== null) {
    return pslExceptionsCache;
  }
  const rules: Set<string> = new Set<string>();
  const lines: string[] = PSL_EXCEPTION_LIST.split('\n');
  for (let i: number = 0; i < lines.length; i++) {
    if (lines[i].length > 0) {
      rules.add(lines[i]);
    }
  }
  pslExceptionsCache = rules;
  return rules;
}

function codePointToString(codePoint: number): string {
  if (codePoint <= 0xFFFF) {
    return String.fromCharCode(codePoint);
  }
  const value: number = codePoint - 0x10000;
  return String.fromCharCode(0xD800 + (value >> 10), 0xDC00 + (value & 0x3FF));
}

/**
 * RFC 3492 punycode 解码（java.net.IDN.toUnicode 的坏标签策略：解不出来就保留原标签）。
 * 对应 .refs/source-utils/README.md 的 IDN 用例。
 */
function punycodeDecode(input: string): string | null {
  const maxInt: number = 2147483647;
  const base: number = 36;
  const tMin: number = 1;
  const tMax: number = 26;
  const skew: number = 38;
  const damp: number = 700;
  const initialBias: number = 72;
  const initialN: number = 128;
  let n: number = initialN;
  let i: number = 0;
  let bias: number = initialBias;
  const output: string[] = [];
  let basic: number = input.lastIndexOf('-');
  if (basic < 0) {
    basic = 0;
  }
  for (let j: number = 0; j < basic; j++) {
    const code: number = input.charCodeAt(j);
    if (code >= 0x80) {
      return null;
    }
    output.push(input.charAt(j));
  }
  let index: number = basic > 0 ? basic + 1 : 0;
  while (index < input.length) {
    const oldi: number = i;
    let w: number = 1;
    let k: number = base;
    while (true) {
      if (index >= input.length) {
        return null;
      }
      const code: number = input.charCodeAt(index);
      index++;
      let digit: number;
      if (code >= 0x30 && code <= 0x39) {
        digit = code - 22;
      } else if (code >= 0x41 && code <= 0x5A) {
        digit = code - 0x41;
      } else if (code >= 0x61 && code <= 0x7A) {
        digit = code - 0x61;
      } else {
        return null;
      }
      if (digit > Math.floor((maxInt - i) / w)) {
        return null;
      }
      i += digit * w;
      const t: number = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias);
      if (digit < t) {
        break;
      }
      if (w > Math.floor(maxInt / (base - t))) {
        return null;
      }
      w *= base - t;
      k += base;
    }
    const outLength: number = output.length + 1;
    let delta: number = i - oldi;
    delta = Math.floor(delta / (oldi === 0 ? damp : 2));
    delta += Math.floor(delta / outLength);
    let k2: number = 0;
    while (delta > Math.floor(((base - tMin) * tMax) / 2)) {
      delta = Math.floor(delta / (base - tMin));
      k2 += base;
    }
    bias = k2 + Math.floor(((base - tMin + 1) * delta) / (delta + skew));
    n += Math.floor(i / outLength);
    i = i % outLength;
    if (n > 0x10FFFF) {
      return null;
    }
    output.splice(i, 0, codePointToString(n));
    i++;
  }
  return output.join('');
}

function idnToUnicode(domain: string): string {
  let hasPunycode: boolean = false;
  for (let i: number = 0; i + 4 <= domain.length; i++) {
    if ((domain.charAt(i) === 'x' || domain.charAt(i) === 'X')
      && (domain.charAt(i + 1) === 'n' || domain.charAt(i + 1) === 'N')
      && domain.charAt(i + 2) === '-'
      && domain.charAt(i + 3) === '-') {
      hasPunycode = true;
      break;
    }
  }
  if (!hasPunycode) {
    return domain;
  }
  const labels: string[] = domain.split('.');
  for (let i: number = 0; i < labels.length; i++) {
    const label: string = labels[i];
    if (label.length > 4 && label.substring(0, 4).toLowerCase() === 'xn--') {
      const decoded: string | null = punycodeDecode(label.substring(4));
      if (decoded !== null) {
        labels[i] = decoded;
      }
    }
  }
  return labels.join('.');
}

function splitDomain(domain: string): string[] {
  const labels: string[] = domain.split('.');
  if (labels.length > 0 && labels[labels.length - 1] === '') {
    labels.pop();
  }
  return labels;
}

/** okhttp PublicSuffixDatabase.findMatchingRule 的等价实现（规则集合 + 例外集合） */
function findMatchingRule(domainLabels: string[]): string[] {
  const rules: Set<string> = pslRules();
  const exceptions: Set<string> = pslExceptions();
  let exact: string | null = null;
  for (let i: number = 0; i < domainLabels.length; i++) {
    const candidate: string = domainLabels.slice(i).join('.');
    if (rules.has(candidate)) {
      exact = candidate;
      break;
    }
  }
  let wildcard: string | null = null;
  if (domainLabels.length > 1) {
    for (let i: number = 0; i < domainLabels.length - 1; i++) {
      const candidate: string = '*.' + domainLabels.slice(i + 1).join('.');
      if (rules.has(candidate)) {
        wildcard = candidate;
        break;
      }
    }
  }
  let exception: string | null = null;
  if (wildcard !== null) {
    for (let i: number = 0; i < domainLabels.length - 1; i++) {
      const candidate: string = domainLabels.slice(i).join('.');
      if (exceptions.has(candidate)) {
        exception = candidate;
        break;
      }
    }
  }
  if (exception !== null) {
    const parts: string[] = exception.split('.');
    parts[0] = '!' + parts[0];
    return parts;
  }
  if (exact === null && wildcard === null) {
    return ['*'];
  }
  const exactLabels: string[] = exact === null ? [] : exact.split('.');
  const wildcardLabels: string[] = wildcard === null ? [] : wildcard.split('.');
  return exactLabels.length > wildcardLabels.length ? exactLabels : wildcardLabels;
}

function effectiveTldPlusOne(domain: string): string | null {
  const unicodeDomain: string = idnToUnicode(domain);
  const domainLabels: string[] = splitDomain(unicodeDomain);
  for (let i: number = 0; i < domainLabels.length; i++) {
    if (domainLabels[i].length === 0) {
      throw new Error('public suffix: empty label');
    }
  }
  const rule: string[] = findMatchingRule(domainLabels);
  if (domainLabels.length === rule.length && rule[0].charAt(0) !== '!') {
    return null;
  }
  const firstLabelOffset: number = rule[0].charAt(0) === '!'
    ? domainLabels.length - rule.length
    : domainLabels.length - (rule.length + 1);
  if (firstLabelOffset < 0) {
    throw new Error('public suffix: negative label offset');
  }
  return splitDomain(domain).slice(firstLabelOffset).join('.');
}

function isIllegalHostChar(code: number): boolean {
  // JDK 27 sun.net.util.IPAddressUtil.checkHostString：ASCII 掩码 + lookalike 分隔符表
  if (code <= 0x20 || code === 0x7F) {
    return true;
  }
  if (code === 0x22 || code === 0x3C || code === 0x3E || code === 0x5C || code === 0x5E
    || code === 0x60 || code === 0x7B || code === 0x7C || code === 0x7D) {
    return true;
  }
  // 与 ASCII 分隔符同形的 Unicode 字符（IPAddressUtil$MASKS.OTHERS）
  if ((code >= 0x2047 && code <= 0x2049) || (code >= 0x2100 && code <= 0x2101)
    || (code >= 0x2105 && code <= 0x2106) || code === 0x2A74
    || (code >= 0xFE55 && code <= 0xFE56) || code === 0xFE5F || code === 0xFE6B
    || code === 0xFF03 || code === 0xFF0F || code === 0xFF1A
    || (code >= 0xFF1F && code <= 0xFF20)) {
    return true;
  }
  return false;
}

function isValidPort(portText: string): boolean {
  if (portText.length === 0) {
    return true;
  }
  let start: number = 0;
  if (portText.charAt(0) === '+' || portText.charAt(0) === '-') {
    start = 1;
    if (portText.length === 1) {
      return false;
    }
  }
  for (let i: number = start; i < portText.length; i++) {
    const code: number = portText.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      return false;
    }
  }
  // java.net.URL 用 Integer.parseInt 解析端口：超出 int 范围即 MalformedURLException
  let value: number = 0;
  for (let i: number = start; i < portText.length; i++) {
    value = value * 10 + (portText.charCodeAt(i) - 0x30);
    if (value > 2147483647) {
      return false;
    }
  }
  return true;
}

/**
 * java.net.URL 的 authority 解析（只覆盖 getBaseUrl 返回的 http(s) 形态）。
 * 与 Java 对齐的要点：host 大小写原样保留；IPv6 host 带方括号；空 host 合法；
 * 端口只接受整数（+/- 前缀也收，和 Integer.parseInt 一致）；非法 host 字符抛错。
 */
function parseUrlHost(baseUrl: string): string {
  const schemeIndex: number = baseUrl.indexOf('://');
  if (schemeIndex <= 0) {
    throw new Error('java.net.URL: missing scheme');
  }
  const rest: string = baseUrl.substring(schemeIndex + 3);
  let authorityEnd: number = rest.length;
  for (let i: number = 0; i < rest.length; i++) {
    const code: number = rest.charCodeAt(i);
    if (code === 0x2F || code === 0x3F || code === 0x23) {
      authorityEnd = i;
      break;
    }
  }
  let authority: string = rest.substring(0, authorityEnd);
  const at: number = authority.lastIndexOf('@');
  if (at >= 0) {
    authority = authority.substring(at + 1);
  }
  let host: string;
  if (authority.length > 0 && authority.charAt(0) === '[') {
    const close: number = authority.indexOf(']');
    if (close < 0) {
      throw new Error('java.net.URL: malformed IPv6 host');
    }
    host = authority.substring(0, close + 1);
    const after: string = authority.substring(close + 1);
    if (after.length > 0) {
      if (after.charAt(0) !== ':') {
        throw new Error('java.net.URL: unexpected authority tail');
      }
      if (!isValidPort(after.substring(1))) {
        throw new Error('java.net.URL: invalid port');
      }
    }
    return host;
  }
  const colon: number = authority.indexOf(':');
  if (colon >= 0) {
    host = authority.substring(0, colon);
    if (!isValidPort(authority.substring(colon + 1))) {
      throw new Error('java.net.URL: invalid port');
    }
  } else {
    host = authority;
  }
  for (let i: number = 0; i < host.length; i++) {
    if (isIllegalHostChar(host.charCodeAt(i))) {
      throw new Error('java.net.URL: illegal host character');
    }
  }
  return host;
}

const IPV4_PATTERN: RegExp = new RegExp(
  '^(25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])\\.(25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])\\.(25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])\\.(25[0-5]|2[0-4][0-9]|[0-1]?[0-9]?[0-9])$');

const IPV6_PATTERN: RegExp = new RegExp(
  '^(([0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}|([0-9a-fA-F]{1,4}:){1,7}:|([0-9a-fA-F]{1,4}:){1,6}:[0-9a-fA-F]{1,4}|([0-9a-fA-F]{1,4}:){1,5}(:[0-9a-fA-F]{1,4}){1,2}|([0-9a-fA-F]{1,4}:){1,4}(:[0-9a-fA-F]{1,4}){1,3}|([0-9a-fA-F]{1,4}:){1,3}(:[0-9a-fA-F]{1,4}){1,4}|([0-9a-fA-F]{1,4}:){1,2}(:[0-9a-fA-F]{1,4}){1,5}|[0-9a-fA-F]{1,4}:((:[0-9a-fA-F]{1,4}){1,6})|:((:[0-9a-fA-F]{1,4}){1,7}|:)|fe80:(:[0-9a-fA-F]{0,4}){0,4}%[0-9a-zA-Z]+|::(ffff(:0{1,4})?:)?((25[0-5]|(2[0-4]|1?[0-9])?[0-9])\\.){3}(25[0-5]|(2[0-4]|1?[0-9])?[0-9])|([0-9a-fA-F]{1,4}:){1,4}:((25[0-5]|(2[0-4]|1?[0-9])?[0-9])\\.){3}(25[0-5]|(2[0-4]|1?[0-9])?[0-9]))$');

function countChar(value: string, target: string): number {
  let count: number = 0;
  for (let i: number = 0; i < value.length; i++) {
    if (value.charAt(i) === target) {
      count++;
    }
  }
  return count;
}

export function isIPv4Address(input: string | null): boolean {
  if (input === null || input.length === 0) {
    return false;
  }
  const first: string = input.charAt(0);
  if (first < '1' || first > '9') {
    return false;
  }
  if (countChar(input, '.') !== 3) {
    return false;
  }
  return IPV4_PATTERN.test(input);
}

export function isIPv6Address(input: string | null): boolean {
  if (input === null || input.indexOf(':') < 0) {
    return false;
  }
  return IPV6_PATTERN.test(input);
}

export function isIPAddress(input: string | null): boolean {
  return isIPv4Address(input) || isIPv6Address(input);
}

function startsWithIgnoreCase(value: string, prefix: string): boolean {
  if (value.length < prefix.length) {
    return false;
  }
  return value.substring(0, prefix.length).toLowerCase() === prefix.toLowerCase();
}

export function getBaseUrl(url: string | null): string | null {
  if (url === null) {
    return null;
  }
  if (startsWithIgnoreCase(url, 'http://') || startsWithIgnoreCase(url, 'https://')) {
    const index: number = url.indexOf('/', 9);
    if (index === -1) {
      return url;
    }
    return url.substring(0, index);
  }
  return null;
}

export function getSubDomain(url: string): string {
  const baseUrl: string | null = getBaseUrl(url);
  if (baseUrl === null) {
    return url;
  }
  try {
    const host: string = parseUrlHost(baseUrl);
    if (isIPAddress(host)) {
      return host;
    }
    const effective: string | null = effectiveTldPlusOne(host);
    return effective === null ? host : effective;
  } catch (err) {
    return baseUrl;
  }
}

export function getSubDomainOrNull(url: string): string | null {
  const baseUrl: string | null = getBaseUrl(url);
  if (baseUrl === null) {
    return null;
  }
  try {
    const host: string = parseUrlHost(baseUrl);
    if (isIPAddress(host)) {
      return host;
    }
    const effective: string | null = effectiveTldPlusOne(host);
    return effective === null ? host : effective;
  } catch (err) {
    return null;
  }
}

// RuleComplete.autoComplete 已按 1:1 落到 entry/src/main/ets/help/RuleComplete.ets（本文件不再内联副本）。

/** 上游 fun getDomain(url: String): String：取 URL host，失败回落 baseUrl（或原 url）。 */
export function getDomain(url: string): string {
  const baseUrl: string | null = getBaseUrl(url);
  if (baseUrl === null) {
    return url;
  }
  try {
    return parseUrlHost(baseUrl);
  } catch (e) {
    return baseUrl;
  }
}

/** 上游 fun isAvailable(): Boolean —— 是否有 WIFI/移动数据/以太网/VPN 之一的活动网络。 */
export function isAvailable(): boolean {
  const network: connection.NetHandle = connection.getDefaultNetSync();
  if (network === null || network === undefined || network.netId === 0) {
    return false;
  }
  const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(network);
  if (caps === null || caps === undefined) {
    return false;
  }
  const types: connection.NetBearType[] = caps.bearerTypes;
  for (let i: number = 0; i < types.length; i++) {
    const type: number = types[i];
    if (type === connection.NetBearType.BEARER_WIFI || type === connection.NetBearType.BEARER_CELLULAR
      || type === connection.NetBearType.BEARER_ETHERNET || type === connection.NetBearType.BEARER_VPN) {
      return true;
    }
  }
  return false;
}

function buildNotNeedEncodingQuery(): boolean[] {
  const bits: boolean[] = new Array<boolean>(256).fill(false);
  for (let i: number = 97; i <= 122; i++) {
    bits[i] = true;
  }
  for (let i: number = 65; i <= 90; i++) {
    bits[i] = true;
  }
  for (let i: number = 48; i <= 57; i++) {
    bits[i] = true;
  }
  const extra: string = '!$&()*+,-./:;=?@[\\]^_`{|}~';
  for (let i: number = 0; i < extra.length; i++) {
    bits[extra.charCodeAt(i)] = true;
  }
  return bits;
}

function buildNotNeedEncodingForm(): boolean[] {
  const bits: boolean[] = new Array<boolean>(256).fill(false);
  for (let i: number = 97; i <= 122; i++) {
    bits[i] = true;
  }
  for (let i: number = 65; i <= 90; i++) {
    bits[i] = true;
  }
  for (let i: number = 48; i <= 57; i++) {
    bits[i] = true;
  }
  const extra: string = '*-._';
  for (let i: number = 0; i < extra.length; i++) {
    bits[extra.charCodeAt(i)] = true;
  }
  return bits;
}

let notNeedEncodingQuery: boolean[] | null = null;
let notNeedEncodingForm: boolean[] | null = null;

function isDigit16Char(c: string): boolean {
  return (c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || (c >= 'a' && c <= 'f');
}

/** 上游 fun encodedQuery(str: String): Boolean（Java URLEncoder 口径：空格为 '+'）。 */
export function encodedQuery(str: string): boolean {
  if (notNeedEncodingQuery === null) {
    notNeedEncodingQuery = buildNotNeedEncodingQuery();
  }
  const bits: boolean[] = notNeedEncodingQuery;
  let needEncode: boolean = false;
  let i: number = 0;
  while (i < str.length) {
    const c: string = str.charAt(i);
    if (bits[str.charCodeAt(i)]) {
      i++;
      continue;
    }
    if (c === '%' && i + 2 < str.length) {
      i++;
      const c1: string = str.charAt(i);
      i++;
      const c2: string = str.charAt(i);
      if (isDigit16Char(c1) && isDigit16Char(c2)) {
        i++;
        continue;
      }
    }
    needEncode = true;
    break;
  }
  return !needEncode;
}

/** 上游 fun encodedForm(str: String): Boolean（application/x-www-form-urlencoded 口径）。 */
export function encodedForm(str: string): boolean {
  if (notNeedEncodingForm === null) {
    notNeedEncodingForm = buildNotNeedEncodingForm();
  }
  const bits: boolean[] = notNeedEncodingForm;
  let needEncode: boolean = false;
  let i: number = 0;
  while (i < str.length) {
    const c: string = str.charAt(i);
    if (bits[str.charCodeAt(i)]) {
      i++;
      continue;
    }
    if (c === '%' && i + 2 < str.length) {
      i++;
      const c1: string = str.charAt(i);
      i++;
      const c2: string = str.charAt(i);
      if (isDigit16Char(c1) && isDigit16Char(c2)) {
        i++;
        continue;
      }
    }
    needEncode = true;
    break;
  }
  return !needEncode;
}

/** 上游 fun getLocalIPAddress(): List<InetAddress> → 返回默认网络 IPv4 非回环地址列表（string[]）。 */
export function getLocalIPAddress(): string[] {
  const addressList: string[] = [];
  const handle: connection.NetHandle = connection.getDefaultNetSync();
  if (handle === null || handle === undefined || handle.netId === 0) {
    return addressList;
  }
  try {
    const properties: connection.ConnectionProperties = connection.getConnectionPropertiesSync(handle);
    const links: connection.LinkAddress[] = properties.linkAddresses;
    for (let i: number = 0; i < links.length; i++) {
      const address: connection.NetAddress = links[i].address;
      if (address.family === 1 && isIPv4Address(address.address)
        && !address.address.startsWith('127.')) {
        addressList.push(address.address);
      }
    }
  } catch (e) {
    // 上游 SocketException 分支 printOnDebug 后返回空表
  }
  return addressList;
}

/** java.net.URL 解析后的基准（仅用于 getAbsoluteURL 的 (URL?, String) 重载）。 */
class ResolvedBase {
  scheme: string = '';
  authority: string = '';
  path: string = '';
  query: string = '';
}

function parseBaseUrl(base: string): ResolvedBase {
  const schemeEnd: number = base.indexOf('://');
  if (schemeEnd <= 0) {
    throw new Error('java.net.URL: no protocol');
  }
  const scheme: string = base.substring(0, schemeEnd);
  if (!/^[a-zA-Z][a-zA-Z0-9+.\-]*$/.test(scheme)) {
    throw new Error('java.net.URL: invalid protocol');
  }
  let rest: string = base.substring(schemeEnd + 3);
  const hashIdx: number = rest.indexOf('#');
  if (hashIdx >= 0) {
    rest = rest.substring(0, hashIdx);
  }
  let query: string = '';
  const qIdx: number = rest.indexOf('?');
  if (qIdx >= 0) {
    query = rest.substring(qIdx);
    rest = rest.substring(0, qIdx);
  }
  const slashIdx: number = rest.indexOf('/');
  const authority: string = slashIdx >= 0 ? rest.substring(0, slashIdx) : rest;
  const path: string = slashIdx >= 0 ? rest.substring(slashIdx) : '';
  let hostPort: string = authority;
  const at: number = authority.lastIndexOf('@');
  if (at >= 0) {
    hostPort = authority.substring(at + 1);
  }
  let host: string = hostPort;
  const colon: number = hostPort.lastIndexOf(':');
  if (colon >= 0 && hostPort.indexOf(']') < colon) {
    host = hostPort.substring(0, colon);
  }
  // Java URL("http://") 允许空 host（authority 为空），toString 走后 scheme + ':' + path 形态；不抛错。
  for (let i: number = 0; i < host.length; i++) {
    if (isIllegalHostChar(host.charCodeAt(i))) {
      throw new Error('java.net.URL: illegal host character');
    }
  }
  const out = new ResolvedBase();
  out.scheme = scheme;
  out.authority = authority;
  out.path = path;
  out.query = query;
  return out;
}

/** RFC 3986 remove_dot_segments 的等价实现（保留目录尾斜杠）。 */
function normalizeDotSegments(path: string): string {
  const trailingSlash: boolean = path.endsWith('/') || path.endsWith('/.') || path.endsWith('/..')
    || path === '.' || path === '..';
  const segs: string[] = path.split('/');
  const out: string[] = [];
  for (let i: number = 0; i < segs.length; i++) {
    const seg: string = segs[i];
    if (seg === '' || seg === '.') {
      continue;
    }
    if (seg === '..') {
      if (out.length > 0) {
        out.pop();
      }
      continue;
    }
    out.push(seg);
  }
  let result: string = path.startsWith('/') ? '/' + out.join('/') : out.join('/');
  if (trailingSlash && !result.endsWith('/')) {
    result += '/';
  }
  return result;
}

/** 上游 URL(baseURL, relativePath) 的对齐解析（http/https 及带 authority 的 scheme）。 */
function joinAuthority(base: ResolvedBase, resultPath: string): string {
  if (base.authority.length > 0) {
    return base.scheme + '://' + base.authority + resultPath;
  }
  return base.scheme + ':' + resultPath;
}

function resolveRelative(base: ResolvedBase, relativePath: string): string {
  let end: number = relativePath.length;
  const q: number = relativePath.indexOf('?');
  const h: number = relativePath.indexOf('#');
  if (q >= 0 && q < end) {
    end = q;
  }
  if (h >= 0 && h < end) {
    end = h;
  }
  const relPath: string = relativePath.substring(0, end);
  let rest: string = relativePath.substring(end);
  let frag: string = '';
  const h2: number = rest.indexOf('#');
  if (h2 >= 0) {
    frag = rest.substring(h2);
    rest = rest.substring(0, h2);
  }
  const query: string = rest;
  const basePath: string = base.path.length > 0 ? normalizeDotSegments(base.path) : '';
  let resultPath: string;
  if (relPath.length === 0) {
    resultPath = basePath;
    if (query.length === 0) {
      return joinAuthority(base, resultPath) + base.query + (frag.length > 0 ? frag : '');
    }
    return joinAuthority(base, resultPath) + query + frag;
  }
  if (relPath.startsWith('/')) {
    resultPath = normalizeDotSegments(relPath);
  } else {
    const effectiveBase: string = basePath.length > 0 ? basePath : '/';
    const slash: number = effectiveBase.lastIndexOf('/');
    const dir: string = slash >= 0 ? effectiveBase.substring(0, slash + 1) : '/';
    resultPath = normalizeDotSegments(dir + relPath);
  }
  return joinAuthority(base, resultPath) + query + frag;
}

/**
 * 上游 fun getAbsoluteURL(baseURL: String?, relativePath: String): String。
 * ArkTS 无重载：URL? 重载内部化为 ResolvedBase（见 getAbsoluteURLFromParsed）。
 */
export function getAbsoluteURL(baseURL: string | null, relativePath: string): string {
  if (baseURL === null || baseURL.length === 0) {
    return ktTrim(relativePath);
  }
  let parsed: ResolvedBase | null = null;
  try {
    const comma: number = baseURL.indexOf(',');
    const head: string = comma >= 0 ? baseURL.substring(0, comma) : baseURL;
    parsed = parseBaseUrl(head);
  } catch (e) {
    // 上游 e.printOnDebug()（调试才打）；解析失败 → 走 (URL? = null) 分支返回 relative.trim()
  }
  return getAbsoluteURLFromParsed(parsed, relativePath);
}

function getAbsoluteURLFromParsed(baseURL: ResolvedBase | null, relativePath: string): string {
  const relativePathTrim: string = ktTrim(relativePath);
  if (baseURL === null) {
    return relativePathTrim;
  }
  if (isAbsUrl(relativePathTrim)) {
    return relativePathTrim;
  }
  if (isDataUrl(relativePathTrim)) {
    return relativePathTrim;
  }
  if (relativePathTrim.startsWith('javascript')) {
    return '';
  }
  let relativeUrl: string = relativePathTrim;
  try {
    if (/^[a-zA-Z][a-zA-Z0-9+.\-]*:/.test(relativePathTrim)) {
      relativeUrl = relativePathTrim;
    } else if (relativePathTrim.startsWith('//')) {
      relativeUrl = baseURL.scheme + ':' + relativePathTrim;
    } else {
      relativeUrl = resolveRelative(baseURL, relativePathTrim);
    }
    return relativeUrl;
  } catch (e) {
    Logger.info('网址拼接出错\n' + String(e));
  }
  return relativeUrl;
}
