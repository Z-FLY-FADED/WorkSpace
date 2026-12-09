import 'dart:convert';
import 'dart:io';

import 'career_link.dart';

enum CareerChannel {
  employer('企业官网'),
  platform('招聘平台'),
  stateOwned('国央企'),
  civilService('公务员招录'),
  publicInstitution('事业单位'),
  university('高校就业网'),
  wechat('高校就业公众号');

  const CareerChannel(this.label);
  final String label;
}

enum CareerPageKind { notice, jobList, platformFeed, wechatFeed }

class CareerSource {
  const CareerSource({
    required this.id,
    required this.name,
    required this.home,
    required this.channel,
    this.kind,
    this.pathPattern = '',
    this.linkSelector = 'a[href], [onclick]',
    this.locationSelector = '',
    this.endpoint,
    this.status = '仅提供官方入口',
  });

  final String id,
      name,
      home,
      pathPattern,
      linkSelector,
      locationSelector,
      status;
  final CareerChannel channel;
  final CareerPageKind? kind;
  final String? endpoint;

  String get address => endpoint ?? home;
}

class CareerUniversity {
  const CareerUniversity({
    required this.id,
    required this.name,
    required this.province,
    required this.level,
    this.website = '',
    this.pathPattern = '',
    this.wechat = '',
    this.evidence = '',
  });

  final String id,
      name,
      province,
      level,
      website,
      pathPattern,
      wechat,
      evidence;

  String get wechatId => 'wechat:$id';

  CareerSource? get employmentSource => website.isEmpty
      ? null
      : CareerSource(
          id: 'university:$id',
          name: name,
          home: website,
          channel: CareerChannel.university,
          kind: pathPattern.isEmpty ? null : CareerPageKind.notice,
          pathPattern: pathPattern,
        );

  CareerSource? wechatSource(Map<String, String> feeds) {
    final feed = feeds[wechatId];
    if (feed == null || wechat.isEmpty) return null;
    return CareerSource(
      id: wechatId,
      name: wechat,
      home: evidence,
      channel: CareerChannel.wechat,
      kind: CareerPageKind.wechatFeed,
      endpoint: feed,
    );
  }
}

List<CareerUniversity> parseCareerUniversities(String text) {
  final manifest = jsonDecode(text) as Map;
  return (manifest['universities'] as List).whereType<Map>().map((row) {
    String field(String key) => row[key] as String? ?? '';
    return CareerUniversity(
      id: field('id'),
      name: field('name'),
      province: field('province'),
      level: field('level'),
      website: field('website'),
      pathPattern: field('path_pattern'),
      wechat: field('wechat'),
      evidence: field('wechat_evidence'),
    );
  }).toList();
}

Future<Map<String, String>> readCareerFeeds(File file) async {
  if (!await file.exists()) return const {};
  final data = jsonDecode(await file.readAsString());
  if (data is! Map<String, dynamic>) {
    throw const FormatException('招聘订阅配置应为来源标识与订阅地址的映射。');
  }
  return data.map((id, url) {
    if (url is! String || careerLink(url) == null) {
      throw FormatException('来源 $id 的招聘订阅地址应为 HTTPS。');
    }
    return MapEntry(id, url);
  });
}

List<CareerSource> careerSources(
  List<CareerUniversity> schools,
  Map<String, String> feeds,
) => [
  for (final (id, name, home) in [
    ('boss', 'BOSS直聘', 'https://www.zhipin.com/'),
    ('liepin', '猎聘', 'https://www.liepin.com/'),
    ('zhaopin', '智联招聘', 'https://www.zhaopin.com/'),
  ])
    CareerSource(
      id: id,
      name: name,
      home: home,
      channel: CareerChannel.platform,
      kind: feeds.containsKey(id) ? CareerPageKind.platformFeed : null,
      endpoint: feeds[id],
      status: '待接入平台授权订阅',
    ),
  ..._publicSources,
  ..._additionalRecruitingSources,
  for (final school in schools) ...[
    ?school.employmentSource,
    ?school.wechatSource(feeds),
  ],
];

const _additionalRecruitingSources = <CareerSource>[
  CareerSource(
    id: 'siemens-cn',
    name: '西门子中国招聘',
    home:
        'https://jobs.siemens.com/en_US/externaljobs/SearchJobs/?42386=%5B812054%5D&42386_format=17546',
    channel: CareerChannel.employer,
    kind: CareerPageKind.jobList,
    pathPattern: r'^/en_US/externaljobs/JobDetail/(?:[^/]+/)?\d+/?$',
    linkSelector: '.article__header__text__title a[href]',
    locationSelector: '.list-item-jobCity',
  ),
  CareerSource(
    id: 'huawei',
    name: '华为招聘',
    home:
        'https://career.huawei.com/reccampportal/globle/huawei-special-recruitment.html',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'catl',
    name: '宁德时代招聘',
    home: 'https://talent.catl.com/',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'byd',
    name: '比亚迪半导体招聘（比亚迪招聘官网）',
    home: 'https://job.byd.com/portal/pc/',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'dji',
    name: '大疆招聘',
    home: 'https://careers.dji.com/zh-CN/',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'geely',
    name: '吉利汽车招聘',
    home: 'https://autojob.geely.com/',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'xpeng',
    name: '小鹏汽车招聘',
    home: 'https://www.xiaopeng.com/join.html',
    channel: CareerChannel.employer,
  ),
  CareerSource(
    id: 'wuling',
    name: '广西汽车集团 / 五菱社会招聘',
    home: 'https://www.wuling.com.cn/social-recruitment',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'capg',
    name: '中汽研汽车试验场招聘',
    home: 'https://www.capg.com.cn/zwzp/',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'gac',
    name: '广汽集团人才招聘',
    home: 'https://www.gacgroup.com/cn/talent#join',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'iguopin',
    name: '国聘招聘平台',
    home: 'https://job.iguopin.com/',
    channel: CareerChannel.stateOwned,
    status: '平台提供浏览器端职位查询',
  ),
  CareerSource(
    id: 'dongfang',
    name: '东方电气集团校园招聘',
    home: 'https://www.dongfang.com/zxns/xyzp.htm',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/info/1396/\d+\.htm$',
  ),
  CareerSource(
    id: 'dongfang-motor',
    name: '东方电气集团东方电机招聘',
    home: 'https://dfem.dongfang.com/rczp/xyzp.htm',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/info/1420/\d+\.htm$',
  ),
  CareerSource(
    id: 'faw',
    name: '中国一汽招聘',
    home: 'https://www.faw.com.cn/fawcn/373692/rlzy17/zpzq/index.html',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'dfmc',
    name: '东风汽车集团招聘',
    home: 'https://www.dfmc.com.cn/zhaopin/zifengongsizhaopin.html',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'crrc',
    name: '中国中车集团招聘',
    home: 'https://crrc.hotjob.cn/?aisiteOutPageId=714859',
    channel: CareerChannel.stateOwned,
  ),
  CareerSource(
    id: 'cnis',
    name: '中国标准化研究院招聘',
    home: 'https://www.cnis.ac.cn/tzgg/',
    channel: CareerChannel.publicInstitution,
    kind: CareerPageKind.notice,
    pathPattern:
        r'^/(?:tzgg|ynbm/rlzyb/rczp/[^/]+)/(?:\d{6}/)?t\d{8}_\d+\.html$',
  ),
  CareerSource(
    id: 'nim',
    name: '中国计量科学研究院招聘',
    home: 'https://www.nim.ac.cn/taxonomy/term/506',
    channel: CareerChannel.publicInstitution,
    kind: CareerPageKind.notice,
    pathPattern: r'^/node/\d+$',
    linkSelector: '.views-row a[href]',
  ),
  CareerSource(
    id: 'scs',
    name: '国家公务员局国考专题',
    home: 'https://bm.scs.gov.cn/kl2027',
    channel: CareerChannel.civilService,
    status: '国考官方入口',
  ),
  CareerSource(
    id: 'mohrss-jobs',
    name: '人社部事业单位公开招聘',
    home:
        'https://www.mohrss.gov.cn/SYrlzyhshbzb/fwyd/SYkaoshizhaopin/zyhgjjgsydwgkzp/',
    channel: CareerChannel.publicInstitution,
    status: '官方页面需要浏览器验证',
  ),
  CareerSource(
    id: 'sh-public-institutions',
    name: '上海市人社局事业单位招聘公告',
    home: 'https://rsj.sh.gov.cn/tzpgg_17408/index.html',
    channel: CareerChannel.publicInstitution,
    kind: CareerPageKind.notice,
    pathPattern: r'^/tzpgg_17408/\d{8}/t\d+_\d+\.html$',
  ),
];

const _publicSources = <CareerSource>[
  CareerSource(
    id: 'sasac',
    name: '国务院国资委招聘',
    home: 'https://www.sasac.gov.cn/n2588035/n2588325/n2588350/index.html',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/n2588035/n2588325/n2588350/c\d+/content\.html$',
  ),
  CareerSource(
    id: 'sasac-sh',
    name: '上海市国资委国企招聘',
    home: 'https://www.gzw.sh.gov.cn/shgzw_xxgk_cqzp/index.html',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/shgzw_xxgk_cqzp/\d{8}/\w+\.html$',
  ),
  CareerSource(
    id: 'sasac-js',
    name: '江苏省国资委通知公告',
    home: 'https://jsgzw.jiangsu.gov.cn/col/col61361/index.html',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/art/\d{4}/\d{1,2}/\d{1,2}/art_\d+_\d+\.html$',
  ),
  CareerSource(
    id: 'guopin',
    name: '国资央企招聘平台',
    home: 'https://cujiuye.iguopin.com/',
    channel: CareerChannel.stateOwned,
    status: '平台提供浏览器端职位查询',
  ),
  CareerSource(
    id: 'crrc-ckgf',
    name: '中车长客人才招聘',
    home: 'https://www.crrcgc.cc/ckgf/128_7635/128_7706/index.html',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/ckgf/\d{4}-\d{2}/\d{2}/article_\d+\.html$',
  ),
  CareerSource(
    id: 'crrc-ly',
    name: '中车洛阳在线招聘',
    home: 'https://www.crrcgc.cc/ly/26_1362/26_1676/index.html',
    channel: CareerChannel.stateOwned,
    kind: CareerPageKind.notice,
    pathPattern: r'^/ly/\d{4}-\d{2}/\d{2}/article_\d+\.html$',
  ),
  CareerSource(
    id: 'ncss',
    name: '国家大学生就业服务平台',
    home: 'https://www.ncss.cn/student/jobs/index.html',
    channel: CareerChannel.university,
  ),
  CareerSource(
    id: 'campus-js',
    name: '江苏 91Job 智慧就业平台',
    home: 'https://www.91job.org.cn/',
    channel: CareerChannel.university,
  ),
  CareerSource(
    id: 'campus-zj',
    name: '浙江 24365 大学生就业服务平台',
    home: 'https://24365.zj.smartedu.cn/',
    channel: CareerChannel.university,
  ),
  CareerSource(
    id: 'campus-sh',
    name: '上海 24365 大学生就业服务平台',
    home: 'https://www.firstjob.shec.edu.cn/',
    channel: CareerChannel.university,
  ),
  CareerSource(
    id: 'seu-me',
    name: '东南大学机械工程学院招聘信息',
    home: 'https://me.seu.edu.cn/1350/listm.htm',
    channel: CareerChannel.university,
    kind: CareerPageKind.notice,
    pathPattern: r'^/\d{4}/\d{4}/c1350a\d+/pagem?\.htm$',
  ),
];
