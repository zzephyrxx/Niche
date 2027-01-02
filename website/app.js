(() => {
  'use strict';

  const FALLBACK_RELEASE = {
    version: 'v0.4.0',
    dmgUrl: 'https://github.com/zzephyrxx/Niche/releases/download/v0.4.0/Niche-0.4.0-macOS-arm64.dmg',
    mirrorDmgUrl: 'https://niche.zephyrxx.top/downloads/Niche-0.4.0-macOS-arm64.dmg',
    sizeText: '2.7 MB',
    sha256: 'efb907a5e6cc9c8a4ad16f803a319235e8112bc2a984de58a1f0cead458af45b'
  };

  const NICHE_GLYPHS = [
    { file: 'Niche-Peek.svg', en: 'Peek', zh: '探头' },
    { file: 'Niche-Grid.svg', en: 'Grid', zh: '方格' },
    { file: 'Niche-Open.svg', en: 'Open', zh: '下探' },
    { file: 'Niche-Stack.svg', en: 'Stack', zh: '叠层' },
    { file: 'Niche-Fold.svg', en: 'Fold', zh: '收折' },
    { file: 'Niche-Dots.svg', en: 'Dots', zh: '双点' },
    { file: 'Niche-More.svg', en: 'More', zh: '三点' },
    { file: 'Niche-Trace.svg', en: 'Trace', zh: '极简线' },
    { file: 'Niche-Blank.svg', en: 'Blank', zh: '纯廓' }
  ];

  const SOLID_PRESETS = ['#3B82F6', '#6366F1', '#10B981', '#F59E0B', '#F43F5E', '#06B6D4', '#334155'];
  const GRADIENT_PRESETS = [
    'linear-gradient(135deg, #3B82F6, #8B5CF6)',
    'linear-gradient(135deg, #F97316, #EC4899)',
    'linear-gradient(135deg, #06B6D4, #10B981)',
    'linear-gradient(135deg, #6366F1, #EC4899)',
    'linear-gradient(135deg, #F59E0B, #EF4444)'
  ];

  // 14 Real Open-Source & Everyday macOS Menu Bar Apps (extracted 64px Retina PNGs)
  const SIM_APPS = [
    {
      id: 'input', en: 'Input Source Pro', zh: '输入法', icon: 'assets/apps/input.png',
      badge: '拼', stateKey: 'inputMode',
      menu: [
        { id: 'pinyin', badge: '拼', en: 'Pinyin — Simplified', zh: '简体拼音' },
        { id: 'abc', badge: 'A', en: 'ABC', zh: 'ABC 英文' },
        { id: 'jp', badge: 'あ', en: 'Hiragana', zh: '日文平假名' }
      ]
    },
    {
      id: 'chatgpt', en: 'ChatGPT', zh: 'ChatGPT', icon: 'assets/apps/chatgpt.png',
      unread: '3', stateKey: 'gptMode',
      menu: [
        { id: 'chat', en: 'Open Companion Bar  ⌥Space', zh: '唤出伴随聊天气泡  ⌥Space' },
        { id: 'voice', en: 'Start Voice Chat', zh: '开始语音对话' },
        { id: 'new', en: 'New Temporary Chat', zh: '新建临时对话' }
      ]
    },
    {
      id: 'gemini', en: 'Gemini', zh: 'Gemini', icon: 'assets/apps/gemini.png',
      stateKey: 'geminiMode',
      menu: [
        { id: 'ask', en: 'Quick Ask', zh: '快速提问' },
        { id: 'screen', en: 'Ask About Screen', zh: '分析当前屏幕' }
      ]
    },
    {
      id: 'clash', en: 'Clash Verge', zh: 'Clash Verge', icon: 'assets/apps/clash.png',
      stateKey: 'clashMode',
      menu: [
        { id: 'rule', en: 'Rule Mode', zh: '规则模式' },
        { id: 'global', en: 'Global Proxy', zh: '全局代理' },
        { id: 'direct', en: 'Direct', zh: '直连模式' }
      ]
    },
    {
      id: 'ghostty', en: 'Ghostty', zh: 'Ghostty', icon: 'assets/apps/ghostty.png',
      stateKey: 'ghosttyMode',
      menu: [
        { id: 'quick', en: 'Toggle Quick Terminal', zh: '唤出快捷终端' },
        { id: 'win', en: 'New Window  ⌘N', zh: '新建终端窗口  ⌘N' }
      ]
    },
    {
      id: 'localsend', en: 'LocalSend', zh: 'LocalSend', icon: 'assets/apps/localsend.png',
      stateKey: 'lsMode',
      menu: [
        { id: 'recv', en: 'Quick Save: On', zh: '快速接收：开启' },
        { id: 'send', en: 'Send Files Nearby…', zh: '局域网发送文件…' }
      ]
    },
    {
      id: 'maccy', en: 'Maccy', zh: 'Maccy 剪贴板', icon: 'assets/apps/maccy.png',
      stateKey: 'maccyMode',
      menu: [
        { id: 'cmd', en: 'xattr -cr /Applications/Niche.app', zh: 'xattr -cr /Applications/Niche.app' },
        { id: 'url', en: 'https://niche.zephyrxx.top/', zh: 'https://niche.zephyrxx.top/' },
        { id: 'clear', en: 'Clear Clipboard History', zh: '清空剪贴板历史' }
      ]
    },
    {
      id: 'monitor', en: 'MonitorControl', zh: 'MonitorControl', icon: 'assets/apps/monitor.png',
      stateKey: 'monMode',
      menu: [
        { id: '100', en: 'Brightness · 100%', zh: '外接屏亮度 · 100%' },
        { id: '75', en: 'Brightness · 75%', zh: '外接屏亮度 · 75%' },
        { id: '50', en: 'Brightness · 50%', zh: '外接屏亮度 · 50%' }
      ]
    },
    {
      id: 'stats', en: 'Stats', zh: 'Stats 监控', icon: 'assets/apps/stats.png',
      stateKey: 'statsMode',
      menu: [
        { id: 'cpu', en: 'CPU: 6% · GPU: 2%', zh: 'CPU: 6% · GPU: 2%' },
        { id: 'net', en: 'Network: ↑ 12 KB/s  ↓ 84 KB/s', zh: '网络: ↑ 12 KB/s  ↓ 84 KB/s' }
      ]
    },
    {
      id: 'pixpin', en: 'PixPin', zh: 'PixPin 截图', icon: 'assets/apps/pixpin.png',
      stateKey: 'pixMode',
      menu: [
        { id: 'shot', en: 'Capture Area  ⇧⌘4', zh: '区域截图  ⇧⌘4' },
        { id: 'scroll', en: 'Long Screenshot', zh: '长截图' },
        { id: 'pin', en: 'Pin Image to Screen', zh: '贴图到桌面' }
      ]
    },
    // Initially sitting in the top macOS Menu Bar (ready to drag into Niche!)
    {
      id: 'iina', en: 'IINA', zh: 'IINA', icon: 'assets/apps/iina.png',
      stateKey: 'iinaMode',
      menu: [
        { id: 'play', en: 'Resume Playback', zh: '继续播放' },
        { id: 'pip', en: 'Picture-in-Picture', zh: '画中画模式' }
      ]
    },
    {
      id: 'keka', en: 'Keka', zh: 'Keka', icon: 'assets/apps/keka.png',
      stateKey: 'kekaMode',
      menu: [
        { id: 'zip', en: 'Compress as ZIP', zh: '压缩为 ZIP' },
        { id: '7z', en: 'Compress as 7z', zh: '压缩为 7z' }
      ]
    },
    {
      id: 'dockdoor', en: 'DockDoor', zh: 'DockDoor', icon: 'assets/apps/dockdoor.png',
      stateKey: 'ddMode',
      menu: [
        { id: 'prev', en: 'Window Preview: On', zh: '悬停窗口预览：开启' },
        { id: 'switch', en: 'Cmd+Tab Switcher', zh: 'Cmd+Tab 切换器' }
      ]
    },
    {
      id: 'obsidian', en: 'Obsidian', zh: 'Obsidian', icon: 'assets/apps/obsidian.png',
      stateKey: 'obsMode',
      menu: [
        { id: 'daily', en: 'Open Daily Note', zh: '打开今日日记' },
        { id: 'quick', en: 'Quick Capture', zh: '快速记录灵感' }
      ]
    }
  ];

  const I18N = {
    en: {
      pageTitle: 'Niche — Hide the clutter. Keep the calm.',
      pageDesc: 'A quiet, restrained Niche for your always-on macOS menu bar apps. Pure AppKit, native Swift 6, macOS 15–27.',
      skip: 'Skip to content',
      'nav.features': 'Features',
      'nav.faq': 'FAQs',
      'nav.changelog': 'Changelog',
      'nav.moreApps': 'More Apps',
      'nav.get': 'Download',
      'works.comingSoon': 'In development, stay tuned',
      'nav.download': 'Download for Mac',
      'hero.whatsNew': 'See what’s new ›',
      'hero.h1': 'Hide the clutter. Keep the calm.<br />For your macOS menu bar.',
      'hero.lede': 'Built in pure AppKit and Swift 6. Tuck always-on menu bar apps behind one quiet icon with unread badges, 4 native materials, and in-place menus.',
      'hero.cta': 'Download for Mac',
      'hero.ctaCn': 'Download for Mac · CN Mirror',
      'hero.mirror': 'China Mirror',
      'hero.factNative': 'Pure AppKit',
      'hero.factLicense': 'GPL-3.0 Open Source',
      'hero.factNoAccount': 'No Account',
      'demo.file': 'File',
      'demo.edit': 'Edit',
      'demo.view': 'View',
      'demo.go': 'Go',
      'demo.window': 'Window',
      'demo.ready': 'Ready',
      'demo.mainBarTitle': 'Main Menu Bar',
      'demo.mainBarHint': 'Drag up to tuck',
      'demo.toggleClutter': 'Show Cluttered Bar',
      'demo.toggleTidy': 'Tuck All into Niche',
      'demo.psst': 'Psst… drag icons between top bar & Niche, tap 「拼」 for native IME icons, or open Settings to try 4 materials, Dark Mode & Live Activity hiding!',
      'demo.disclaimer': 'Note: This interactive preview may not reflect the latest release in real time; please refer to the downloaded macOS app.',
      'sim.tabGeneral': 'General',
      'sim.tabAppearance': 'Appearance',
      'sim.tabOrganize': 'Organize',
      'sim.tabIgnore': 'Ignore',
      'sim.tabPerms': 'Permissions',
      'sim.tabAbout': 'About',
      'feat.1t': 'Zero-simulation hiding',
      'feat.1d': 'Native per-app menu bar visibility on macOS 27+ with single-file access & macOS 15–26 fallback.',
      'feat.2t': 'One icon, unread badges',
      'feat.2d': 'No divider arrows, no notch clipping — surface unread red badges even while apps stay tucked.',
      'feat.3t': 'Live drag & quiet clicks',
      'feat.3d': 'Drag between top bar and Niche with live slot preview, ignore unwanted apps, and open menus cleanly.',
      'feat.4t': 'Pure native app',
      'feat.4d': '100% Pure AppKit & Swift 6. Zero Electron, runs entirely locally on your Mac.',
      'dmg.ribbon': 'Hide the clutter. Keep the calm.',
      'dmg.welcome': 'Welcome to Niche',
      'dmg.sub': 'Drag Niche into Applications and let your menu bar breathe again',
      'dmg.footer': 'A quiet, restrained home for your always-on menu bar apps',
      'download.button': 'Download DMG',
      'download.buttonCn': 'Download DMG · CN Mirror',
      'download.mirrorButton': 'China Mirror Download',
      'download.cnRouted': 'Routed to China Mirror',
      'download.altGithub': 'Download from GitHub Releases',
      'download.orAltGithub': 'or download from GitHub Releases',
      'gk.title': 'Seeing "Niche is damaged / Move to Trash"?',
      'gk.desc': 'Because Niche is free and unsigned (no paid Apple Developer ID), macOS quarantines downloads. After dragging to <strong>Applications</strong>, run once in Terminal:',
      'gk.copy': 'Copy',
      'gk.copied': 'Copied',
      'gk.fallback': 'Permission denied? Click to copy sudo command',
      'privacy.title': 'Private by architecture.',
      'privacy.subtitle': '100% local-first. Everything stays on your Mac with zero cloud uploads.',
      'privacy.p1Name': 'Accessibility',
      'privacy.p1Desc': 'Discovers menu bar items, mirrors menus, and forwards clicks. Never logs keystrokes.',
      'privacy.p2Name': 'Native Hide (macOS 27+)',
      'privacy.p2Desc': 'Updates per-app menu bar visibility cleanly with zero simulated mouse drags.',
      'privacy.p3Name': 'Screen Recording',
      'privacy.p3Desc': 'Samples backdrop luminance for label legibility strictly in RAM — never saved or uploaded.',
      'privacy.required': 'Required',
      'privacy.optional': 'Optional',
      'faq.title': 'FAQs',
      'faq.q1': 'Why does macOS say "damaged / move to Trash"?',
      'faq.a1': 'Apple Gatekeeper flags unsigned open-source downloads. Running <code>xattr -cr /Applications/Niche.app</code> once safely clears the quarantine attribute.',
      'faq.q2': 'macOS 15–26 vs macOS 27+?',
      'faq.a2': 'macOS 27+ uses native per-app visibility hiding with zero divider glyphs; macOS 15–26 switches automatically to compatibility mode.',
      'faq.q3': 'Clicks stopped working after an update?',
      'faq.a3': 'Ad-hoc signatures change across versions. Re-toggle <strong>Accessibility</strong> once in <strong>Niche Settings → Permissions</strong>.',
      'faq.q4': 'Does Niche work on Intel Macs?',
      'faq.a4': 'Pre-built DMGs target Apple Silicon (<code>arm64</code>). Intel users can build locally in seconds with Swift 6 via <code>./Scripts/build-dmg.sh</code>.',
      'cl.title': 'Changelog',
      'cl.subtitle': 'Every release, distilled to what matters.',
      'cl.allReleases': 'All GitHub Releases',
      'cl.latest': 'Latest',
      'cl.tag.new': 'New',
      'cl.tag.imp': 'Improved',
      'cl.tag.fix': 'Fixed',
      'cl.tag.init': 'Launch',
      'cl.v040.sum': 'Buffered update confirmation, responsive header badge, custom scroll direction & Tree-Branch Settings',
      'cl.v040.b1': '<strong>Buffered Update Confirmation &amp; Skip-to-Latest</strong>: review changes &amp; size before downloading, skip versions cleanly, and always jump straight to the newest release.',
      'cl.v040.b2': '<strong>Responsive Header Update Badge</strong>: System Blue <code>↑ vX.Y.Z</code> pill on wide panels, morphing into a clean frameless icon on narrow columns without clipping.',
      'cl.v040.b3': '<strong>Custom Scroll Direction, Icon-Only IME &amp; Tree-Branch Sub-Rows</strong>: configurable down/up scroll, optical IME icon alignment, rounded <code>L</code>-branch Settings guides, and 40% slimmer scrollbar.',
      'cl.v040.b4': 'Fixed intermittent Live Activity white-icon flash, laggy menu tracking when Settings is closed, narrow-panel right whitespace, and squished IME menu icons.',
      'cl.v030.sum': '4 native materials, global Dark Mode, Live Activity pill hider & native input icons',
      'cl.v030.b1': '<strong>4 Native Materials</strong>: System, Paper (warm parchment / walnut), airy Glass, and Solid.',
      'cl.v030.b2': '<strong>Global Appearance &amp; Hide Live Activity Pill (macOS 27.3+)</strong>: System / Light / Dark across panel &amp; Settings, plus single-file opt-in pill &amp; leftover icon hiding.',
      'cl.v030.b3': '<strong>Frameless [A]/[拼] Input Icons &amp; Settings Polish</strong>: native system IME badges, Minimal Icons switch, 200–900 ms hover delay, and unified Niche naming.',
      'cl.v030.b4': 'Fixed second-click toggle reopen, right-click hover misfire, interior click transparency jump, and segmented control artifacts.',
      'cl.v020.sum': 'Unread badges, Ignore tab, live slot drag reordering & header update pill',
      'cl.v020.b1': 'Unread red badges for tucked apps, dedicated Ignore tab, header update pill, one-click pause hiding &amp; seamless restart.',
      'cl.v020.b2': 'Live slot preview while dragging, true single-row horizontal mode, modifier click passthrough &amp; quieter menu clicks.',
      'cl.v020.b3': 'Fixed self-hiding edge cases, popover z-order occlusion, accidental window dragging &amp; multi-display / full-screen positioning.',
      'cl.v011.sum': 'Full English / Chinese localization & Retina light/dark screenshots',
      'cl.v011.b1': 'Instant bilingual UI switching (System / English / 简体中文) without restarting, plus updated Retina documentation.',
      'cl.v010.sum': 'Initial public preview — Pure AppKit macOS menu bar alcove',
      'cl.v010.b1': 'Single-icon menu bar hiding with native macOS 27 visibility (15–26 auto fallback), ⌘ drag-and-drop &amp; built-in GitHub Release updater.',
      'closing.title': 'Ready to quiet your menu bar?',
      'closing.sub': 'macOS 15 Sequoia – macOS 27 · Apple Silicon · Free & Open Source',
      'footer.brandDesc': 'A quiet, restrained alcove for your always-on macOS menu bar apps. 100% pure AppKit & Swift 6.',
      'footer.colProduct': 'Product',
      'footer.linkInstall': 'Download DMG',
      'footer.colOpenSource': 'Open Source',
      'footer.linkRepo': 'GitHub Repository',
      'footer.linkReleases': 'Releases',
      'footer.linkIssues': 'Report Issue',
      'footer.linkLicense': 'GPL-3.0 License',
      'footer.linkTrademark': 'Brand & Artwork Policy',
      'footer.colApps': 'More Apps',
      'footer.decklySoon': 'Deckly (In development)',
      'footer.copyright': '© 2027 Zephyrxx · Free & Open Source Software (GNU GPL-3.0)'
    },
    zh: {
      pageTitle: 'Niche — 藏起杂乱，保留从容 · macOS 菜单栏收纳',
      pageDesc: '极致轻量、纯原生 AppKit 打造的 macOS 菜单栏收纳与隐藏工具（支持 macOS 15 Sequoia – macOS 27 Golden Gate）。',
      skip: '跳至正文',
      'nav.features': '核心特性',
      'nav.faq': '常见问题',
      'nav.changelog': '更新日志',
      'nav.moreApps': '更多作品',
      'nav.get': '下载',
      'works.comingSoon': '开发中，敬请期待',
      'nav.download': '下载 Mac 版',
      'hero.whatsNew': '看看有哪些新变化 ›',
      'hero.h1': '藏起杂乱，保留从容。<br />献给你的 macOS 菜单栏。',
      'hero.lede': '纯原生 AppKit 与 Swift 6 打造。用一个安静克制的图标收敛常驻菜单栏应用，保留未读红点、4 档原生材质与就地菜单交互。',
      'hero.cta': '下载 Mac 版',
      'hero.ctaCn': '下载 Mac 版 · 国内高速',
      'hero.mirror': '国内加速下载',
      'hero.factNative': '纯原生 AppKit',
      'hero.factLicense': 'GPL-3.0 开源',
      'hero.factNoAccount': '无需账号',
      'demo.file': '文件',
      'demo.edit': '编辑',
      'demo.view': '显示',
      'demo.go': '前往',
      'demo.window': '窗口',
      'demo.ready': '就绪',
      'demo.mainBarTitle': '主菜单栏',
      'demo.mainBarHint': '向上拖入收纳',
      'demo.toggleClutter': '全部放回顶栏对比',
      'demo.toggleTidy': '一键全部收纳进 Niche',
      'demo.psst': '真实可体验！点击「拼」切换原生输入法图标，拖放收纳排序，或点齿轮体验 4 档原生材质、深色模式与隐藏实时活动胶囊。',
      'demo.disclaimer': '注：此处为网页交互预览，最新版本的界面与效果可能尚未实时更新至此，请以实际下载版本为准。',
      'sim.tabGeneral': '常规',
      'sim.tabAppearance': '外观',
      'sim.tabOrganize': '整理',
      'sim.tabIgnore': '忽略',
      'sim.tabPerms': '权限',
      'sim.tabAbout': '关于',
      'feat.1t': '零模拟原生隐藏',
      'feat.1d': 'macOS 27+ 支持单文件授权原生按应用隐藏，macOS 15–26 自动回退兼容模式。',
      'feat.2t': '唯一图标 · 未读红点',
      'feat.2d': '告别多余分隔符与刘海裁切；收纳后依然可在 Niche 与顶栏看到未读红点提醒。',
      'feat.3t': '实时腾位拖拽与忽略',
      'feat.3d': '拖拽排序实时预览空位，支持独立「忽略」页排除无关应用，点击更安静稳妥。',
      'feat.4t': '纯原生应用',
      'feat.4d': '100% 纯 AppKit + Swift 6 打造，无 Electron 负担，完全本地运行、轻盈克制。',
      'dmg.ribbon': '藏起杂乱，保留从容。',
      'dmg.welcome': '欢迎使用 Niche',
      'dmg.sub': '拖动左侧图标到 Applications，让菜单栏重回呼吸感',
      'dmg.footer': '给常驻后台的菜单栏应用，一方安静克制的壁龛',
      'download.button': '下载 DMG 安装包',
      'download.buttonCn': '下载 DMG · 国内高速',
      'download.mirrorButton': '国内加速下载（镜像）',
      'download.cnRouted': '已自动切换国内高速源',
      'download.altGithub': '从 GitHub Releases 下载',
      'download.orAltGithub': '或从 GitHub Releases 下载',
      'gk.title': '首次打开提示「已损坏，应移到废纸篓」？',
      'gk.desc': '因开源免费分发暂未购买付费 Apple Developer ID 公证证书，macOS 会为下载镜像添加隔离标记。拖入 <strong>Applications（应用程序）</strong> 后在终端运行一次即可：',
      'gk.copy': '一键复制',
      'gk.copied': '已复制',
      'gk.fallback': '如提示权限不足，点击复制管理员命令',
      'privacy.title': '从架构起，本地优先。',
      'privacy.subtitle': '100% 本地优先，所有配置与操作均留在本机，零云端上传。',
      'privacy.p1Name': '辅助功能（Accessibility）',
      'privacy.p1Desc': '用于发现菜单栏项、镜像下拉菜单与转发点击，绝不记录键盘输入。',
      'privacy.p2Name': '原生隐藏（macOS 27+）',
      'privacy.p2Desc': '直接更新按应用菜单栏可见性配置，零鼠标模拟无感隐藏。',
      'privacy.p3Name': '屏幕录制（Screen Recording）',
      'privacy.p3Desc': '仅在内存中实时采样背景亮度以自适应文字清晰度，绝不保存或上传。',
      'privacy.required': '必需',
      'privacy.optional': '可选',
      'faq.title': '常见问题',
      'faq.q1': '为什么提示「已损坏，无法打开，应移到废纸篓」？',
      'faq.a1': 'macOS Gatekeeper 会拦截未公证的网络下载应用。在终端执行一次 <code>xattr -cr /Applications/Niche.app</code> 即可安全解除隔离。',
      'faq.q2': 'macOS 15–26 和 macOS 27+ 有什么区别？',
      'faq.a2': 'macOS 27+ 使用原生按应用隐藏配置，无需额外分隔图标；macOS 15–26 自动回退至兼容模式。',
      'faq.q3': '更新版本后点击 Niche 图标无响应怎么办？',
      'faq.a3': '临时签名更新后代码哈希变化，在 <strong>Niche 设置 → 权限</strong> 重新勾选一次「辅助功能」即可恢复。',
      'faq.q4': '支持 Intel 芯片的 Mac 吗？',
      'faq.a4': '预编译 DMG 面向 Apple Silicon（<code>arm64</code>）。Intel 用户可用 Swift 6 运行 <code>./Scripts/build-dmg.sh</code> 从源码秒级构建。',
      'cl.title': '更新日志',
      'cl.subtitle': '每次迭代的关键改进，一目了然。',
      'cl.allReleases': '查看 GitHub 全部 Release',
      'cl.latest': '最新',
      'cl.tag.new': '新增',
      'cl.tag.imp': '优化',
      'cl.tag.fix': '修复',
      'cl.tag.init': '首发',
      'cl.v040.sum': '更新确认缓冲、全宽度自适应升级提示、顶栏轻滑方向与树形折线子项',
      'cl.v040.b1': '<strong>更新检测缓冲确认 &amp; 跨版本直达最新</strong>：自动与手动检查先展示版本对比、包体积与更新摘要等待确认，支持一键「跳过此版」与随时撤销，跳过多版后仍直达最新正式版。',
      'cl.v040.b2': '<strong>面板顶栏全宽度自适应升级提示</strong>：宽面板展示克制的系统蓝 <code>↑ vX.Y.Z</code> 微胶囊，窄列面板自动切换为无外框升级图标，任何列宽都不裁切。',
      'cl.v040.b3': '<strong>顶栏轻滑方向、输入法仅显示图标与树形子项引导</strong>：支持自定义下滑/上滑展开、输入法图标光学对齐、设置页圆角 <code>L</code> 形折线子项引导及更轻盈的 4.5pt 细滚动条。',
      'cl.v040.b4': '修复实时活动残留白图标间歇闪现、关闭设置窗口后菜单高亮卡顿、窄列面板右侧留白及输入法右键图标横向挤压变形。',
      'cl.v030.sum': '4 档原生材质、全局深色模式、隐藏实时活动胶囊与原生输入法图标',
      'cl.v030.b1': '<strong>4 档原生材质</strong>：跟随系统 / 纸感（浅米宣纸 · 深色暖胡桃）/ 玻璃 / 纯色。',
      'cl.v030.b2': '<strong>全局深色模式 &amp; 隐藏实时活动胶囊（macOS 27.3+）</strong>：面板与设置同步切换深浅，支持单文件授权隐藏胶囊及残留图标。',
      'cl.v030.b3': '<strong>原生无框 [A]/[拼] 输入法图标与设置重修</strong>：全 6 页精修、新增「精简图标」开关与 200–900 ms 悬停延迟，统一中英品牌命名。',
      'cl.v030.b4': '修复二次点击未收起、右键误触悬停、内部点击突然变透以及切换深浅/材质时的分段按钮残影问题。',
      'cl.v020.sum': '未读红点提醒、独立「忽略」页、实时空位拖拽与顶栏更新微胶囊',
      'cl.v020.b1': '新增隐藏应用未读红点提醒、独立「忽略」双栏设置页、顶栏星尘更新微胶囊、一键暂停隐藏与无感重启。',
      'cl.v020.b2': '支持实时空位预览拖拽排序、横向铺平一行模式、修饰键透传以及更安静稳妥的弹窗点击体验。',
      'cl.v020.b3': '修复极端场景自藏、弹窗层级遮挡、误拖应用主窗口及多屏/全屏定位异常。',
      'cl.v011.sum': '完整中英双语支持与实机双色截图',
      'cl.v011.b1': '新增完整中英双语界面（跟随系统 / 简体中文 / English），即时切换无需重启，并补充 2× Retina 实机截图。',
      'cl.v010.sum': '首个公开预览版 · 纯原生 AppKit 菜单栏收纳',
      'cl.v010.b1': '单图标菜单栏收纳、macOS 27 原生按应用隐藏（15–26 自动兼容回退）、⌘ 双向拖拽与内置 GitHub Release 自动更新。',
      'closing.title': '准备好安静你的菜单栏了吗？',
      'closing.sub': 'macOS 15 Sequoia – macOS 27 · Apple Silicon · 免费开源',
      'footer.brandDesc': '给常驻后台的 macOS 菜单栏应用，一方安静克制的壁龛。100% 纯原生 AppKit 与 Swift 6。',
      'footer.colProduct': '产品',
      'footer.linkInstall': '下载安装包',
      'footer.colOpenSource': '开源与协议',
      'footer.linkRepo': 'GitHub 仓库',
      'footer.linkReleases': '版本发布',
      'footer.linkIssues': '反馈问题',
      'footer.linkLicense': 'GPL-3.0 协议',
      'footer.linkTrademark': '商标与素材政策',
      'footer.colApps': '更多作品',
      'footer.decklySoon': 'Deckly（开发中）',
      'footer.copyright': '© 2027 Zephyrxx · 自由开源软件（GNU GPL-3.0）'
    }
  };

  const state = {
    lang: document.documentElement.getAttribute('lang') === 'zh-CN' ? 'zh' : 'en',
    theme: document.documentElement.getAttribute('data-theme') || 'light',
    isChinaIP: false,
    panelOpen: true,
    viewMode: 'grid', // 'grid' | 'list'
    gridCols: '5',    // '3' | '4' | '5' | 'single'
    borderEnabled: true,
    shadowEnabled: true,
    showMainBarStrip: true,
    showBadges: true,
    hoverOpen: false,
    hoverDelayMs: 400,
    autoCollapse: false,
    material: 'system',       // 'system' | 'paper' | 'glass' | 'solid'
    simAppearance: 'system',  // 'system' | 'light' | 'dark'
    hideLiveActivity: false,
    hideLiveLeftover: false,
    minimalIcons: false,
    updateStatus: 'available', // 'available' | 'ready' | 'skipped'
    updateSheetOpen: false,
    logoColorMode: 'mono', // 'mono' | 'solid' | 'gradient'
    logoSolidColor: SOLID_PRESETS[0],
    logoGradient: GRADIENT_PRESETS[0],
    activeGlyph: 'Niche-Peek.svg',
    settingsOpen: false,
    settingsTab: 'general',
    activeMenuApp: null,
    // Ordered arrays for authentic live reordering & drag-and-drop!
    tuckedOrder: ['input', 'chatgpt', 'gemini', 'clash', 'ghostty', 'localsend', 'maccy', 'monitor', 'stats', 'pixpin'],
    mainBarOrder: ['iina', 'keka', 'dockdoor', 'obsidian'],
    ignoredIds: new Set(),
    demoValues: {
      inputMode: 'pinyin', gptMode: 'chat', geminiMode: 'ask', clashMode: 'rule',
      ghosttyMode: 'quick', lsMode: 'recv', maccyMode: 'cmd', monMode: '75',
      statsMode: 'cpu', pixMode: 'shot', iinaMode: 'play', kekaMode: 'zip',
      ddMode: 'prev', obsMode: 'daily'
    }
  };

  const appById = Object.fromEntries(SIM_APPS.map((a) => [a.id, a]));
  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

  function t(key) {
    return (I18N[state.lang] && I18N[state.lang][key]) || I18N.en[key] || key;
  }

  function appLabel(app) {
    return state.lang === 'zh' ? app.zh : app.en;
  }

  function applyLanguage(lang) {
    state.lang = lang === 'zh' ? 'zh' : 'en';
    document.documentElement.setAttribute('lang', state.lang === 'zh' ? 'zh-CN' : 'en');
    document.title = t('pageTitle');
    const desc = $('meta[name="description"]');
    if (desc) desc.setAttribute('content', t('pageDesc'));

    $$('[data-i18n]').forEach((el) => {
      const key = el.getAttribute('data-i18n');
      const val = t(key);
      if (key === 'hero.h1' || key === 'gk.desc' || key.startsWith('faq.a') || key.startsWith('cl.v')) {
        el.innerHTML = val;
      } else {
        el.textContent = val;
      }
    });

    const langLbl = $('#langToggleLabel');
    if (langLbl) langLbl.textContent = state.lang === 'zh' ? 'EN' : '中文';
    $$('.lang-btn').forEach((btn) => {
      btn.setAttribute('aria-pressed', String(btn.dataset.langChoice === state.lang));
    });

    renderSimulatedDesktop();
    applyDownloadRouting();
    if (state.settingsOpen) renderSimSettingsTab();
    updateClock();
    try { localStorage.setItem('niche-lang', state.lang); } catch (e) {}
  }

  function applyTheme(theme) {
    state.theme = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', state.theme);
    syncSimAppearance();
    try { localStorage.setItem('niche-theme', state.theme); } catch (e) {}
  }

  function syncSimAppearance() {
    const screen = $('#macScreen');
    if (!screen) return;
    const resolved = state.simAppearance === 'system' ? state.theme : state.simAppearance;
    screen.setAttribute('data-sim-theme', resolved);
  }

  function getTargetPanelWidth() {
    if (window.innerWidth <= 680) return $('#nichePanel')?.getBoundingClientRect().width || 300;
    if (state.viewMode === 'list') return 272;
    if (state.gridCols === '3') return 232;
    if (state.gridCols === '4') return 244;
    if (state.gridCols === 'single') return 420;
    return 294;
  }

  function alignArrow() {
    const trigger = $('#nicheTrigger');
    const panel = $('#nichePanel');
    if (!trigger || !panel) return;
    const tRect = trigger.getBoundingClientRect();
    const pRect = panel.getBoundingClientRect();
    if (pRect.width <= 0) return;
    const targetW = getTargetPanelWidth();
    const finalLeft = pRect.right - targetW;
    const center = tRect.left + tRect.width / 2 - finalLeft;
    const clamped = Math.max(26, Math.min(targetW - 26, center));
    panel.style.setProperty('--arrow-left', `${clamped.toFixed(1)}px`);
  }

  function updateClock() {
    const el = $('#menubarClock');
    if (!el) return;
    const now = new Date();
    const hh = String(now.getHours()).padStart(2, '0');
    const mm = String(now.getMinutes()).padStart(2, '0');
    const dEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const dZh = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    el.textContent = `${state.lang === 'zh' ? dZh[now.getDay()] : dEn[now.getDay()]} ${hh}:${mm}`;
    requestAnimationFrame(alignArrow);
  }

  function setPanelOpen(open) {
    state.panelOpen = open;
    const panel = $('#nichePanel');
    const trigger = $('#nicheTrigger');
    if (!panel || !trigger) return;
    panel.classList.toggle('is-open', open);
    trigger.classList.toggle('is-open', open);
    trigger.setAttribute('aria-expanded', String(open));
    if (!open) closeMirroredMenu();
    requestAnimationFrame(alignArrow);
  }

  function closeMirroredMenu() {
    state.activeMenuApp = null;
    const m = $('#mirroredMenu');
    if (m) {
      m.hidden = true;
      m.innerHTML = '';
    }
    $$('.np-tile').forEach((el) => el.classList.remove('is-selected'));
  }

  function renderUpdateIndicator() {
    const pill = $('#npUpdatePill');
    const arrow = $('#npUpdArrow');
    const ver = $('#npUpdVer');
    const sheet = $('#npUpdateSheet');
    if (!pill) return;
    pill.hidden = state.updateStatus === 'skipped';
    const isReady = state.updateStatus === 'ready';
    pill.classList.toggle('is-ready', isReady);
    if (arrow) arrow.textContent = isReady ? '↻' : '↑';
    if (ver) ver.textContent = activeReleaseVersion || FALLBACK_RELEASE.version;

    if (!sheet) return;
    sheet.hidden = !state.updateSheetOpen;
    if (!state.updateSheetOpen) return;
    const zh = state.lang === 'zh';
    const targetVer = activeReleaseVersion || FALLBACK_RELEASE.version;
    sheet.innerHTML = `
      <div class="upd-sheet-title">
        <span>${isReady ? (zh ? '更新包已就绪' : 'Update Ready') : (zh ? '发现新版本' : 'Update Available')}</span>
        <span class="upd-sheet-ver">v0.3.0 → ${targetVer} · 2.7 MB</span>
      </div>
      <p class="upd-sheet-desc">${zh
        ? '含更新确认缓冲、顶栏自适应升级提示、自定义轻滑方向与树形子项设置引导。'
        : 'Buffered update confirmation, responsive header badge, custom scroll direction & Tree-Branch Settings.'}</p>
      <div class="upd-sheet-actions">
        <button type="button" class="upd-btn-sec" id="updSkipBtn">${zh ? '跳过此版' : 'Skip'}</button>
        <button type="button" class="upd-btn-pri ${isReady ? 'is-ready' : ''}" id="updActionBtn">
          ${isReady ? (zh ? '重启并更新' : 'Restart & Update') : (zh ? '确认下载' : 'Download')}
        </button>
      </div>
    `;
    $('#updSkipBtn', sheet)?.addEventListener('click', (e) => {
      e.stopPropagation();
      state.updateStatus = 'skipped';
      state.updateSheetOpen = false;
      renderUpdateIndicator();
      setFooterStatus(zh ? `已跳过 ${targetVer}` : `Skipped ${targetVer}`);
    });
    $('#updActionBtn', sheet)?.addEventListener('click', (e) => {
      e.stopPropagation();
      if (state.updateStatus === 'available') {
        state.updateStatus = 'ready';
        state.updateSheetOpen = false;
        renderUpdateIndicator();
        setFooterStatus(zh ? `${targetVer} 已下载就绪，点击绿色胶囊重启更新` : `${targetVer} downloaded & ready`);
      } else {
        state.updateStatus = 'skipped';
        state.updateSheetOpen = false;
        renderUpdateIndicator();
        setFooterStatus(zh ? `已升级至最新 ${targetVer} ✓` : `Updated to ${targetVer} ✓`);
      }
    });
  }

  function applyGlyphStyle() {
    const url = `url('assets/icons/${state.activeGlyph}')`;
    const fill = state.logoColorMode === 'solid'
      ? state.logoSolidColor
      : state.logoColorMode === 'gradient'
        ? state.logoGradient
        : 'currentColor';

    ['#menubarGlyph', '#panelHeaderGlyph', '#prefBannerGlyph'].forEach((id) => {
      const el = $(id);
      if (el) {
        el.style.setProperty('--glyph-url', url);
        el.style.setProperty('--glyph-fill', fill);
      }
    });
  }

  function setFooterStatus(text) {
    const el = $('#npFooterStatus');
    if (el) el.textContent = text;
  }

  // ========================================================================
  // ATOMIC POINTER DRAG-AND-DROP ENGINE (Top Bar <-> Alcove <-> Reorder!)
  // ========================================================================

  const drag = {
    active: false,
    started: false,
    appId: null,
    origin: null, // 'tucked' | 'menubar' | 'mainstrip'
    sourceEl: null,
    startX: 0,
    startY: 0,
    overPanel: false,
    overRelease: false,
    overTopBar: false,
    reorderTargetId: null,
    wasPanelClosed: false
  };

  function beginDragTracking(e, appId, origin, sourceEl) {
    if (e.button !== 0) return;
    e.stopPropagation();
    drag.active = true;
    drag.started = false;
    drag.appId = appId;
    drag.origin = origin;
    drag.sourceEl = sourceEl;
    drag.startX = e.clientX;
    drag.startY = e.clientY;
    drag.overPanel = false;
    drag.overRelease = false;
    drag.overTopBar = false;
    drag.reorderTargetId = null;
    drag.wasPanelClosed = !state.panelOpen;
  }

  function onGlobalPointerMove(e) {
    if (!drag.active) return;
    const dx = e.clientX - drag.startX;
    const dy = e.clientY - drag.startY;

    if (!drag.started) {
      if (Math.hypot(dx, dy) < 5) return;
      drag.started = true;
      closeMirroredMenu();

      const app = appById[drag.appId];
      const ghost = $('#dragGhost');
      if (ghost && app) {
        ghost.innerHTML = `<img src="${app.icon}" alt="" />`;
        ghost.hidden = false;
      }
      if (drag.sourceEl) drag.sourceEl.classList.add('is-dragging-source');

      if (drag.origin === 'menubar' || drag.origin === 'mainstrip') {
        // Cmd+Drag Auto-Popup: immediately reveal Niche panel + Top Drop-In Banner!
        if (!state.panelOpen) setPanelOpen(true);
        const banner = $('#npTopDropBanner');
        if (banner && app) {
          banner.hidden = false;
          banner.classList.remove('is-hot');
          banner.textContent = state.lang === 'zh'
            ? `↓ 拖到此处松手，收纳「${app.zh}」到 Niche`
            : `↓ Drop here to tuck ${app.en}`;
        }
      } else if (drag.origin === 'tucked') {
        // Tucked Drag: swap Quiet Footer into Bottom Release Pill!
        const footer = $('#npFooter');
        const rel = $('#npBottomRelease');
        if (footer) footer.hidden = true;
        if (rel) {
          rel.hidden = false;
          rel.classList.remove('is-hot');
          rel.textContent = state.lang === 'zh'
            ? '↓ 拖至此处或顶部菜单栏放回主栏'
            : '↓ Drop here or on top bar to restore';
        }
      }
    }

    // Move floating 38x38 ghost smoothly
    const ghost = $('#dragGhost');
    if (ghost) {
      ghost.style.left = `${e.clientX}px`;
      ghost.style.top = `${e.clientY}px`;
    }

    const x = e.clientX;
    const y = e.clientY;
    const panel = $('#nichePanel');
    const body = $('#npBody');
    const topBar = $('#macosMenubar');
    const topBanner = $('#npTopDropBanner');
    const bottomRel = $('#npBottomRelease');
    const mainStrip = $('#npMainBarSection');
    const app = appById[drag.appId];

    if (drag.origin === 'menubar' || drag.origin === 'mainstrip') {
      const pRect = panel.getBoundingClientRect();
      const inside = x >= pRect.left - 14 && x <= pRect.right + 14 && y >= pRect.top - 10 && y <= pRect.bottom + 14;
      drag.overPanel = inside;
      panel.classList.toggle('is-drop-targeted', inside);
      if (topBanner && app) {
        topBanner.classList.toggle('is-hot', inside);
        topBanner.textContent = inside
          ? (state.lang === 'zh' ? `✓ 松手即可收纳「${app.zh}」到 Niche` : `✓ Release to tuck ${app.en}`)
          : (state.lang === 'zh' ? `↓ 拖到此处松手，收纳「${app.zh}」到 Niche` : `↓ Drop here to tuck ${app.en}`);
      }
    } else if (drag.origin === 'tucked') {
      // Check release zones: Bottom Release Pill, Main Bar Strip, OR Top macOS Menu Bar!
      const rRect = bottomRel.getBoundingClientRect();
      const tbRect = topBar.getBoundingClientRect();
      const msRect = mainStrip && !mainStrip.hidden ? mainStrip.getBoundingClientRect() : null;

      const hitBottom = x >= rRect.left - 10 && x <= rRect.right + 10 && y >= rRect.top - 6 && y <= rRect.bottom + 24;
      const hitStrip = msRect && x >= msRect.left && x <= msRect.right && y >= msRect.top && y <= msRect.bottom;
      const hitTop = x >= tbRect.left && x <= tbRect.right && y >= tbRect.top - 12 && y <= tbRect.bottom + 14;

      drag.overRelease = Boolean(hitBottom || hitStrip || hitTop);
      drag.overTopBar = Boolean(hitTop);

      topBar.classList.toggle('is-drop-target', hitTop);
      if (mainStrip) mainStrip.classList.toggle('is-hot', Boolean(hitStrip));
      if (bottomRel) {
        bottomRel.classList.toggle('is-hot', drag.overRelease);
        bottomRel.textContent = drag.overRelease
          ? (state.lang === 'zh' ? '✓ 松手放回主菜单栏' : '✓ Release to restore to menu bar')
          : (state.lang === 'zh' ? '↓ 拖至此处或顶部菜单栏放回主栏' : '↓ Drop here or on top bar to restore');
      }

      // Check live reorder target inside tucked body
      drag.reorderTargetId = null;
      $$('.np-tile', body).forEach((tile) => {
        const tid = tile.dataset.app;
        const rect = tile.getBoundingClientRect();
        const hit = !drag.overRelease && tid !== drag.appId && x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom;
        tile.classList.toggle('is-reorder-target', hit);
        if (hit) drag.reorderTargetId = tid;
      });
    }
  }

  function onGlobalPointerUp() {
    if (!drag.active) return;

    const wasStarted = drag.started;
    const appId = drag.appId;
    const origin = drag.origin;
    const overPanel = drag.overPanel;
    const overRelease = drag.overRelease;
    const reorderTargetId = drag.reorderTargetId;
    const app = appById[appId];

    // Reset drag chrome cleanly
    drag.active = false;
    drag.started = false;
    if (drag.sourceEl) drag.sourceEl.classList.remove('is-dragging-source');
    const ghost = $('#dragGhost');
    if (ghost) { ghost.hidden = true; ghost.innerHTML = ''; }
    $('#nichePanel')?.classList.remove('is-drop-targeted');
    $('#macosMenubar')?.classList.remove('is-drop-target');
    $('#npMainBarSection')?.classList.remove('is-hot');
    const topBanner = $('#npTopDropBanner');
    if (topBanner) { topBanner.hidden = true; topBanner.classList.remove('is-hot'); }
    const bottomRel = $('#npBottomRelease');
    if (bottomRel) { bottomRel.hidden = true; bottomRel.classList.remove('is-hot'); }
    const footer = $('#npFooter');
    if (footer) footer.hidden = false;
    $$('.np-tile.is-reorder-target').forEach((el) => el.classList.remove('is-reorder-target'));

    if (!wasStarted) {
      // Short click! Trigger normal click action
      if (origin === 'tucked') {
        const tile = $(`.np-tile[data-app="${appId}"]`);
        if (state.activeMenuApp === appId) closeMirroredMenu();
        else if (tile && app) openMirroredMenu(app, tile, false);
      } else if (origin === 'menubar' || origin === 'mainstrip') {
        // Quick hint on click, or tuck smoothly
        tuckApp(appId);
      }
      return;
    }

    // Completed drag! Commit atomic state change
    if ((origin === 'menubar' || origin === 'mainstrip') && overPanel) {
      tuckApp(appId);
    } else if (origin === 'tucked' && overRelease) {
      restoreApp(appId);
    } else if (origin === 'tucked' && reorderTargetId) {
      reorderTucked(appId, reorderTargetId);
    }
  }

  function tuckApp(appId) {
    const app = appById[appId];
    if (!app) return;
    state.mainBarOrder = state.mainBarOrder.filter((id) => id !== appId);
    if (!state.tuckedOrder.includes(appId)) state.tuckedOrder.push(appId);
    renderSimulatedDesktop();
    setFooterStatus(state.lang === 'zh' ? `已收纳「${app.zh}」` : `Tucked ${app.en}`);
    if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
  }

  function restoreApp(appId) {
    const app = appById[appId];
    if (!app) return;
    state.tuckedOrder = state.tuckedOrder.filter((id) => id !== appId);
    if (!state.mainBarOrder.includes(appId)) state.mainBarOrder.push(appId);
    renderSimulatedDesktop();
    setFooterStatus(state.lang === 'zh' ? `已放回「${app.zh}」` : `Restored ${app.en}`);
    if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
  }

  function reorderTucked(fromId, toId) {
    const fromIdx = state.tuckedOrder.indexOf(fromId);
    const toIdx = state.tuckedOrder.indexOf(toId);
    if (fromIdx < 0 || toIdx < 0 || fromIdx === toIdx) return;
    state.tuckedOrder.splice(fromIdx, 1);
    state.tuckedOrder.splice(toIdx, 0, fromId);
    renderSimulatedDesktop();
    const app = appById[fromId];
    if (app) setFooterStatus(state.lang === 'zh' ? `已调整「${app.zh}」位置` : `Reordered ${app.en}`);
  }

  // ========================================================================
  // RENDER SIMULATED DESKTOP + NICHE ALCOVE PANEL
  // ========================================================================

  function renderSimulatedDesktop() {
    const tucked = state.tuckedOrder.filter((id) => !state.ignoredIds.has(id)).map((id) => appById[id]).filter(Boolean);
    const visible = state.mainBarOrder.filter((id) => !state.ignoredIds.has(id)).map((id) => appById[id]).filter(Boolean);

    // Adaptive top-bar unread indicator dot (v0.2.0)
    const dotEl = $('#menubarUnreadDot');
    if (dotEl) {
      const hasUnread = state.showBadges && tucked.some((a) => Boolean(a.unread));
      dotEl.hidden = !hasUnread;
    }

    // 1. Top macOS Menu Bar live draggable apps
    const liveWrap = $('#mbLiveApps');
    if (liveWrap) {
      liveWrap.innerHTML = '';
      visible.forEach((app) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'mb-app-status-btn';
        btn.title = state.lang === 'zh'
          ? `拖动「${app.zh}」到 Niche 即可收纳`
          : `Drag ${app.en} into Niche to tuck`;
        btn.innerHTML = app.id === 'input'
          ? `<span class="mb-ime-glyph">${app.badge || '拼'}</span>`
          : `<img src="${app.icon}" alt="${appLabel(app)}" draggable="false" />`;
        btn.addEventListener('pointerdown', (e) => beginDragTracking(e, app.id, 'menubar', btn));
        liveWrap.appendChild(btn);
      });
    }

    // 1.5 v0.3.0 Live Activity Pill & Independent Leftover Icon
    const laPill = $('#mbLiveActivityPill');
    const laLeftover = $('#mbLiveActivityLeftover');
    if (laPill) laPill.classList.toggle('is-hidden', state.hideLiveActivity);
    if (laLeftover) laLeftover.classList.toggle('is-hidden', !state.hideLiveActivity || state.hideLiveLeftover);

    // 2. Dock clutter/tidy toggle & 4-Material quick cycle pill
    const toggleBtn = $('#barModeToggleBtn');
    if (toggleBtn) {
      const sp = toggleBtn.querySelector('span');
      const mostlyTucked = tucked.length >= visible.length;
      if (sp) sp.textContent = mostlyTucked ? t('demo.toggleClutter') : t('demo.toggleTidy');
    }
    const matLbl = $('#dockMaterialLabel');
    if (matLbl) {
      const zh = state.lang === 'zh';
      const names = {
        system: zh ? '材质 · 系统' : 'Mat · System',
        paper: zh ? '材质 · 纸感' : 'Mat · Paper',
        glass: zh ? '材质 · 玻璃' : 'Mat · Glass',
        solid: zh ? '材质 · 纯色' : 'Mat · Solid'
      };
      matLbl.textContent = names[state.material] || names.system;
    }

    // 3. Niche panel attributes & count
    const panel = $('#nichePanel');
    const body = $('#npBody');
    if (!panel || !body) return;

    panel.setAttribute('data-view', state.viewMode);
    panel.setAttribute('data-cols', state.gridCols);
    panel.setAttribute('data-border', state.borderEnabled ? 'on' : 'off');
    panel.setAttribute('data-shadow', state.shadowEnabled ? 'on' : 'off');
    panel.setAttribute('data-material', state.material);
    syncSimAppearance();
    renderUpdateIndicator();

    const colNum = state.gridCols === 'single' ? Math.max(5, Math.min(8, tucked.length || 5)) : Number(state.gridCols);
    body.style.setProperty('--grid-cols', String(colNum));

    const countEl = $('#npCount');
    if (countEl) {
      countEl.textContent = state.lang === 'zh'
        ? (tucked.length > 0 ? `${tucked.length} 项` : '空置')
        : (tucked.length === 1 ? '1 item' : `${tucked.length} items`);
    }

    body.innerHTML = '';
    if (tucked.length === 0) {
      const empty = document.createElement('div');
      empty.style.cssText = 'grid-column: 1 / -1; text-align:center; padding: 14px 0; font-size: 11.5px; opacity: 0.6;';
      empty.textContent = state.lang === 'zh' ? '从顶部菜单栏拖动图标到此处即可收纳' : 'Drag any icon from the top menu bar here';
      body.appendChild(empty);
    } else {
      tucked.forEach((app) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'np-tile';
        btn.dataset.app = app.id;
        btn.setAttribute('role', 'listitem');
        btn.title = appLabel(app);

        if (app.id === 'input') {
          const ime = document.createElement('span');
          ime.className = 'np-ime-glyph';
          ime.textContent = app.badge || '拼';
          btn.appendChild(ime);
        } else {
          const img = document.createElement('img');
          img.src = app.icon;
          img.alt = appLabel(app);
          img.className = 'np-tile-img';
          img.draggable = false;
          btn.appendChild(img);
        }

        if (state.showBadges && app.unread) {
          const ub = document.createElement('span');
          ub.className = 'np-unread-badge';
          ub.textContent = app.unread;
          btn.appendChild(ub);
        }

        const name = document.createElement('span');
        name.className = 'np-tile-name';
        name.textContent = appLabel(app);
        btn.appendChild(name);

        btn.addEventListener('mouseenter', () => {
          if (!drag.started) setFooterStatus(appLabel(app));
        });
        btn.addEventListener('mouseleave', () => {
          if (!drag.started && !state.activeMenuApp) setFooterStatus(t('demo.ready'));
        });
        btn.addEventListener('pointerdown', (e) => beginDragTracking(e, app.id, 'tucked', btn));
        btn.addEventListener('contextmenu', (e) => {
          e.preventDefault();
          e.stopPropagation();
          openMirroredMenu(app, btn, true);
        });
        body.appendChild(btn);
      });
    }

    // 4. Optional Bottom "Main Menu Bar" Quick-Drag Strip
    const stripSec = $('#npMainBarSection');
    const stripGrid = $('#npMainBarGrid');
    if (stripSec && stripGrid) {
      stripSec.hidden = !state.showMainBarStrip || visible.length === 0;
      stripGrid.innerHTML = '';
      visible.forEach((app) => {
        const chip = document.createElement('button');
        chip.type = 'button';
        chip.className = 'np-main-chip';
        chip.title = state.lang === 'zh' ? `向上拖动收纳「${app.zh}」` : `Drag up to tuck ${app.en}`;
        chip.innerHTML = app.id === 'input'
          ? `<span class="np-main-ime-glyph">${app.badge || '拼'}</span>`
          : `<img src="${app.icon}" alt="${appLabel(app)}" draggable="false" />`;
        chip.addEventListener('pointerdown', (e) => beginDragTracking(e, app.id, 'mainstrip', chip));
        stripGrid.appendChild(chip);
      });
    }

    applyGlyphStyle();
    requestAnimationFrame(alignArrow);
  }

  function openMirroredMenu(app, tileEl, managementOnly) {
    const menu = $('#mirroredMenu');
    const panel = $('#nichePanel');
    if (!menu || !panel) return;

    state.activeMenuApp = app.id;
    $$('.np-tile').forEach((el) => el.classList.toggle('is-selected', el === tileEl));
    menu.innerHTML = '';

    const hdr = document.createElement('div');
    hdr.className = 'mirror-header-lbl';
    hdr.textContent = managementOnly
      ? (state.lang === 'zh' ? `Niche 管理 · ${app.zh}` : `Niche · ${app.en}`)
      : appLabel(app);
    menu.appendChild(hdr);

    if (!managementOnly) {
      const curVal = state.demoValues[app.stateKey];
      app.menu.forEach((opt) => {
        const row = document.createElement('button');
        row.type = 'button';
        row.className = 'mirror-item';
        row.setAttribute('role', 'menuitem');
        row.innerHTML = `<span>${state.lang === 'zh' ? opt.zh : opt.en}</span><span>${opt.id === curVal ? '✓' : ''}</span>`;
        row.addEventListener('click', (e) => {
          e.stopPropagation();
          state.demoValues[app.stateKey] = opt.id;
          if (app.id === 'input' && opt.badge) {
            app.badge = opt.badge;
            renderSimulatedDesktop();
          }
          setFooterStatus(state.lang === 'zh' ? `已执行：${opt.zh}` : opt.en);
          closeMirroredMenu();
          if (state.autoCollapse) setPanelOpen(false);
        });
        menu.appendChild(row);
      });

      const sep = document.createElement('div');
      sep.className = 'mirror-sep';
      menu.appendChild(sep);
    }

    const releaseBtn = document.createElement('button');
    releaseBtn.type = 'button';
    releaseBtn.className = 'mirror-item';
    releaseBtn.textContent = state.lang === 'zh' ? '放回顶部主菜单栏' : 'Restore to Menu Bar';
    releaseBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      closeMirroredMenu();
      restoreApp(app.id);
    });
    menu.appendChild(releaseBtn);

    const ignoreBtn = document.createElement('button');
    ignoreBtn.type = 'button';
    ignoreBtn.className = 'mirror-item';
    ignoreBtn.textContent = state.lang === 'zh' ? '在 Niche 中忽略' : 'Ignore in Niche';
    ignoreBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      closeMirroredMenu();
      state.ignoredIds.add(app.id);
      renderSimulatedDesktop();
      setFooterStatus(state.lang === 'zh' ? `已忽略「${app.zh}」` : `Ignored ${app.en}`);
      if (state.settingsOpen && (state.settingsTab === 'ignore' || state.settingsTab === 'organize')) renderSimSettingsTab();
    });
    menu.appendChild(ignoreBtn);

    const tRect = tileEl.getBoundingClientRect();
    const pRect = panel.getBoundingClientRect();
    const left = Math.max(8, Math.min(pRect.width - 212, tRect.left - pRect.left - 8));
    menu.style.left = `${left}px`;
    menu.hidden = false;
  }

  // ========================================================================
  // 1:1 SIMULATED 5-TAB MACOS PREFERENCE WINDOW (SettingsWindowController.swift)
  // ========================================================================

  function renderSimSettingsTab() {
    const content = $('#simWinContent');
    const titleEl = $('#simPrefTitle');
    if (!content) return;

    const zh = state.lang === 'zh';
    const tabNames = {
      general: zh ? '常规' : 'General',
      appearance: zh ? '外观' : 'Appearance',
      organize: zh ? '整理' : 'Organize',
      ignore: zh ? '忽略' : 'Ignore',
      permissions: zh ? '权限' : 'Permissions',
      about: zh ? '关于' : 'About'
    };

    if (titleEl) titleEl.textContent = `Niche · ${tabNames[state.settingsTab]}`;
    const simWinEl = $('#simSettings');
    if (simWinEl) simWinEl.classList.toggle('is-minimal-icons', state.minimalIcons);
    $$('.sim-tb-btn').forEach((btn) => {
      const act = btn.dataset.simTab === state.settingsTab;
      btn.classList.toggle('is-active', act);
      btn.setAttribute('aria-selected', String(act));
    });

    const rowIco = (pathD) => `<svg class="pref-row-ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${pathD}</svg>`;

    if (state.settingsTab === 'general') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? '菜单栏' : 'Menu Bar'}</h4>
        <div class="pref-card">
          <div class="pref-menubar-banner">
            <div class="pref-mini-bar">
              <span style="display:inline-flex;align-items:center;gap:6px;"><svg width="10" height="12"><use href="#apple-glyph"/></svg> Finder</span>
              <span style="display:inline-flex;align-items:center;gap:10px;">
                ${!state.hideLiveActivity
                  ? `<span class="pref-mini-la-pill"><svg aria-hidden="true"><use href="#autonomous-control-glyph"/></svg><span>2</span></span>`
                  : (!state.hideLiveLeftover
                      ? `<span class="pref-mini-la-leftover" aria-hidden="true"><svg aria-hidden="true"><use href="#autonomous-control-glyph"/></svg></span>`
                      : '')}
                <span class="pref-mini-pill"><span class="glyph-mask" id="prefBannerGlyph" style="--glyph-url: url('assets/icons/${state.activeGlyph}')"></span></span>
                <span>18:20</span>
              </span>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '图标样式' : 'Icon Style'}</span>
                <span class="pref-row-sub">${zh ? '选择显示在顶部菜单栏的 Niche 图标（实时生效）' : 'Choose the Niche emblem shown in the menu bar (live)'}</span>
              </div>
            </div>
          </div>
          <div class="pref-logo-row" id="prefLogoRow"></div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<circle cx="12" cy="12" r="9"/><path d="M12 3v18"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '图标颜色' : 'Icon Color'}</span>
                <span class="pref-row-sub">${zh ? '单色随系统自动反转，也可自定义纯色或渐变' : 'Adapts to macOS menu bar or uses custom color'}</span>
              </div>
            </div>
            <div class="mac-seg" id="prefColorSeg">
              <button type="button" data-cm="mono" class="${state.logoColorMode === 'mono' ? 'is-active' : ''}">${zh ? '单色' : 'Mono'}</button>
              <button type="button" data-cm="solid" class="${state.logoColorMode === 'solid' ? 'is-active' : ''}">${zh ? '纯色' : 'Solid'}</button>
              <button type="button" data-cm="gradient" class="${state.logoColorMode === 'gradient' ? 'is-active' : ''}">${zh ? '渐变' : 'Gradient'}</button>
            </div>
          </div>
          ${state.logoColorMode !== 'mono' ? '<div class="pref-swatches" id="prefSwatches"></div>' : ''}
        </div>

        <h4 class="pref-sec-title">${zh ? '唤出与实时活动（v0.3.0）' : 'Trigger & Live Activity (v0.3.0)'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<path d="M3 12h18"/><rect x="6" y="7" width="12" height="10" rx="5"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '隐藏实时活动胶囊（macOS 27.3+）' : 'Hide Live Activity Pill (macOS 27.3+)'}</span>
                <span class="pref-row-sub">${zh ? '单文件授权隐藏顶栏实时活动胶囊，免关 SIP' : 'Hide menu bar Live Activity pill via single-file permission'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swHideLive" role="switch" aria-checked="${state.hideLiveActivity}"></button>
          </div>
          ${state.hideLiveActivity ? `
          <div class="pref-row pref-row-child">
            <div class="pref-row-left">
              ${rowIco('<circle cx="12" cy="12" r="5"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '同时隐藏实时活动残留图标' : 'Also Hide Leftover Live Activity Icon'}</span>
                <span class="pref-row-sub">${zh ? '独立控制隐藏胶囊收起后留下的系统残留小图标' : 'Independently hide the leftover menu bar indicator icon'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swHideLeftover" role="switch" aria-checked="${state.hideLiveLeftover}"></button>
          </div>` : ''}
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<path d="M12 2v4M12 18v4M4.93 4.93l2.83 2.83M16.24 16.24l2.83 2.83"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '悬停展开' : 'Open Niche on Hover'}</span>
                <span class="pref-row-sub">${zh ? '鼠标停留在顶栏 Niche 图标上静默展开' : 'Hover the Niche menu bar icon to reveal quietly'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swHoverOpen" role="switch" aria-checked="${state.hoverOpen}"></button>
          </div>
          <div class="pref-row pref-row-child">
            <div class="pref-row-left">
              ${rowIco('<circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15 14"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '悬停延迟' : 'Hover Delay'}</span>
                <span class="pref-row-sub">${zh ? '200–900 ms 可调（默认 400 ms，步长 50 ms）' : 'Adjustable 200–900 ms (400 ms default, 50 ms step)'}</span>
              </div>
            </div>
            <div class="mac-range-wrap">
              <input type="range" class="mac-range" id="rgHoverDelay" min="200" max="900" step="50" value="${state.hoverDelayMs}" />
              <span class="mac-range-val" id="rgHoverDelayVal">${state.hoverDelayMs} ms</span>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<polyline points="18 15 12 9 6 15"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '点击图标后自动收起' : 'Auto-Collapse After Click'}</span>
                <span class="pref-row-sub">${zh ? '关闭后 Niche 保持常开，适合连续操作多个后台应用' : 'Keep open when disabled for multiple interactions'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swAutoCollapse" role="switch" aria-checked="${state.autoCollapse}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '透出隐藏应用未读红点' : 'Show Hidden App Badges'}</span>
                <span class="pref-row-sub">${zh ? '收纳后仍显示未读红点数字，并在顶栏叠加细微提示红点' : 'Display unread badges on tucked icons & menu bar dot'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swShowBadges" role="switch" aria-checked="${state.showBadges}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<line x1="4" y1="6" x2="20" y2="6"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="18" x2="14" y2="18"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '精简图标' : 'Minimal Icons'}</span>
                <span class="pref-row-sub">${zh ? '隐藏设置行左侧线性图标，界面更清爽' : 'Hide monochrome leading icons in Settings rows'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swMinimalIcons" role="switch" aria-checked="${state.minimalIcons}"></button>
          </div>
        </div>
      `;

      const logoRow = $('#prefLogoRow', content);
      NICHE_GLYPHS.forEach((g) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = `pref-logo-tile${state.activeGlyph === g.file ? ' is-selected' : ''}`;
        b.title = zh ? g.zh : g.en;
        b.innerHTML = `<span class="glyph-mask" style="--glyph-url: url('assets/icons/${g.file}')"></span>`;
        b.addEventListener('click', () => {
          state.activeGlyph = g.file;
          applyGlyphStyle();
          renderSimSettingsTab();
        });
        logoRow.appendChild(b);
      });

      $$('#prefColorSeg button', content).forEach((btn) => {
        btn.addEventListener('click', () => {
          state.logoColorMode = btn.dataset.cm;
          applyGlyphStyle();
          renderSimSettingsTab();
        });
      });

      const swWrap = $('#prefSwatches', content);
      if (swWrap) {
        const list = state.logoColorMode === 'solid' ? SOLID_PRESETS : GRADIENT_PRESETS;
        list.forEach((val) => {
          const s = document.createElement('button');
          s.type = 'button';
          const sel = state.logoColorMode === 'solid' ? state.logoSolidColor === val : state.logoGradient === val;
          s.className = `pref-swatch${sel ? ' is-selected' : ''}`;
          s.style.background = val;
          s.addEventListener('click', () => {
            if (state.logoColorMode === 'solid') state.logoSolidColor = val;
            else state.logoGradient = val;
            applyGlyphStyle();
            renderSimSettingsTab();
          });
          swWrap.appendChild(s);
        });
      }

      $('#swHideLive', content)?.addEventListener('click', () => {
        state.hideLiveActivity = !state.hideLiveActivity;
        if (!state.hideLiveActivity) state.hideLiveLeftover = false;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $('#swHideLeftover', content)?.addEventListener('click', () => {
        state.hideLiveLeftover = !state.hideLiveLeftover;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $('#swHoverOpen', content)?.addEventListener('click', () => {
        state.hoverOpen = !state.hoverOpen;
        renderSimSettingsTab();
      });
      $('#rgHoverDelay', content)?.addEventListener('input', (e) => {
        state.hoverDelayMs = Number(e.target.value) || 400;
        const lbl = $('#rgHoverDelayVal', content);
        if (lbl) lbl.textContent = `${state.hoverDelayMs} ms`;
      });
      $('#swAutoCollapse', content)?.addEventListener('click', () => {
        state.autoCollapse = !state.autoCollapse;
        renderSimSettingsTab();
      });
      $('#swShowBadges', content)?.addEventListener('click', () => {
        state.showBadges = !state.showBadges;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $('#swMinimalIcons', content)?.addEventListener('click', () => {
        state.minimalIcons = !state.minimalIcons;
        renderSimSettingsTab();
      });
      applyGlyphStyle();

    } else if (state.settingsTab === 'appearance') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? 'Niche 面板（v0.3.0）' : 'Niche Panel (v0.3.0)'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>')}
              <span class="pref-row-title">${zh ? '深色模式' : 'Appearance'}</span>
            </div>
            <div class="mac-seg" id="prefThemeSeg">
              <button type="button" data-ap="system" class="${state.simAppearance === 'system' ? 'is-active' : ''}">${zh ? '跟随系统' : 'System'}</button>
              <button type="button" data-ap="light" class="${state.simAppearance === 'light' ? 'is-active' : ''}">${zh ? '浅色' : 'Light'}</button>
              <button type="button" data-ap="dark" class="${state.simAppearance === 'dark' ? 'is-active' : ''}">${zh ? '深色' : 'Dark'}</button>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/>')}
              <span class="pref-row-title">${zh ? '材质' : 'Material'}</span>
            </div>
            <div class="mac-seg" id="prefMatSeg">
              <button type="button" data-mat="system" class="${state.material === 'system' ? 'is-active' : ''}">${zh ? '跟随系统' : 'System'}</button>
              <button type="button" data-mat="paper" class="${state.material === 'paper' ? 'is-active' : ''}">${zh ? '纸感' : 'Paper'}</button>
              <button type="button" data-mat="glass" class="${state.material === 'glass' ? 'is-active' : ''}">${zh ? '玻璃' : 'Glass'}</button>
              <button type="button" data-mat="solid" class="${state.material === 'solid' ? 'is-active' : ''}">${zh ? '纯色' : 'Solid'}</button>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<rect x="3" y="3" width="18" height="18" rx="4"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '细腻描边边框' : 'Hairline Rim Border'}</span>
                <span class="pref-row-sub">${zh ? '沿圆角与顶部三角箭头连续勾勒 0.5pt 光学轮廓' : 'Traces a continuous 0.5pt edge along panel & arrow'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swBorder" role="switch" aria-checked="${state.borderEnabled}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<circle cx="12" cy="12" r="8"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '柔和圆角阴影' : 'Soft Drop Shadow'}</span>
                <span class="pref-row-sub">${zh ? '贴合面板与箭头轮廓的外廓悬浮阴影' : 'Soft exterior shadow matching the popover silhouette'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swShadow" role="switch" aria-checked="${state.shadowEnabled}"></button>
          </div>
        </div>

        <h4 class="pref-sec-title">${zh ? '排版与模块' : 'Layout & Modules'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '网格列数' : 'Grid Columns'}</span>
                <span class="pref-row-sub">${zh ? '实时调整右侧 Niche 面板宽度与排列' : 'Adjusts panel width and columns live'}</span>
              </div>
            </div>
            <div class="mac-seg" id="prefColsSeg">
              <button type="button" data-cols="3" class="${state.gridCols === '3' ? 'is-active' : ''}">3</button>
              <button type="button" data-cols="4" class="${state.gridCols === '4' ? 'is-active' : ''}">4</button>
              <button type="button" data-cols="5" class="${state.gridCols === '5' ? 'is-active' : ''}">5</button>
              <button type="button" data-cols="single" class="${state.gridCols === 'single' ? 'is-active' : ''}">${zh ? '单行' : 'Row'}</button>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '显示应用名称' : 'Show App Names'}</span>
                <span class="pref-row-sub">${zh ? '切换为单列名称列表视图' : 'Switches Niche to single-column list'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swListMode" role="switch" aria-checked="${state.viewMode === 'list'}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-left">
              ${rowIco('<rect x="3" y="4" width="18" height="4" rx="1.5"/><rect x="3" y="12" width="18" height="8" rx="2"/>')}
              <div class="pref-row-text">
                <span class="pref-row-title">${zh ? '底部「主菜单栏」快拖区' : 'Bottom "Main Menu Bar" Strip'}</span>
                <span class="pref-row-sub">${zh ? '在 Niche 内展示可见主栏图标，支持上下互拖收纳' : 'Shows visible top-bar apps inside Niche for quick drag'}</span>
              </div>
            </div>
            <button type="button" class="mac-switch" id="swMainStrip" role="switch" aria-checked="${state.showMainBarStrip}"></button>
          </div>
        </div>
      `;

      $$('#prefThemeSeg button', content).forEach((btn) => {
        btn.addEventListener('click', () => {
          state.simAppearance = btn.dataset.ap;
          syncSimAppearance();
          renderSimSettingsTab();
        });
      });
      $$('#prefMatSeg button', content).forEach((btn) => {
        btn.addEventListener('click', () => {
          state.material = btn.dataset.mat;
          renderSimulatedDesktop();
          renderSimSettingsTab();
        });
      });
      $('#swBorder', content)?.addEventListener('click', () => {
        state.borderEnabled = !state.borderEnabled;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $('#swShadow', content)?.addEventListener('click', () => {
        state.shadowEnabled = !state.shadowEnabled;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $$('#prefColsSeg button', content).forEach((btn) => {
        btn.addEventListener('click', () => {
          state.gridCols = btn.dataset.cols;
          state.viewMode = 'grid';
          renderSimulatedDesktop();
          renderSimSettingsTab();
        });
      });
      $('#swListMode', content)?.addEventListener('click', () => {
        state.viewMode = state.viewMode === 'list' ? 'grid' : 'list';
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });
      $('#swMainStrip', content)?.addEventListener('click', () => {
        state.showMainBarStrip = !state.showMainBarStrip;
        renderSimulatedDesktop();
        renderSimSettingsTab();
      });

    } else if (state.settingsTab === 'organize') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? '顶栏与 Niche 收纳状态（实时同步）' : 'Tucked & Menu Bar Items (Live)'}</h4>
        <div class="pref-card" id="prefOrgCard"></div>
        <h4 class="pref-sec-title">${zh ? '快捷操作' : 'Quick Gestures'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '⌘ + 拖动顶栏图标' : '⌘ + Drag from Menu Bar'}</span>
              <span class="pref-row-sub">${zh ? 'Niche 自动弹出面板，拖入松手即收纳隐藏' : 'Niche opens automatically — drop into the panel to tuck'}</span>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '向下拖出或右键图标' : 'Drag Out or ⌥ + Right-Click'}</span>
              <span class="pref-row-sub">${zh ? '放回顶部主菜单栏，或在 Niche 内自由拖拽排序' : 'Restore to main menu bar or reorder inside Niche'}</span>
            </div>
          </div>
        </div>
      `;
      const card = $('#prefOrgCard', content);
      SIM_APPS.forEach((app) => {
        const isTucked = state.tuckedOrder.includes(app.id);
        const row = document.createElement('div');
        row.className = 'pref-row';
        row.innerHTML = `
          <span style="display:inline-flex;align-items:center;gap:9px;">
            <img src="${app.icon}" width="20" height="20" style="border-radius:5px" alt="" />
            <span class="pref-row-title">${appLabel(app)}</span>
          </span>
        `;
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'copy-pill';
        btn.style.cssText = isTucked
          ? 'background:var(--surface-tint);color:var(--ink);font-size:11px;padding:4px 10px;'
          : 'background:#0071e3;color:#fff;font-size:11px;padding:4px 10px;';
        btn.textContent = isTucked ? (zh ? '放回顶栏' : 'Restore') : (zh ? '收纳进 Niche' : 'Tuck');
        btn.addEventListener('click', () => {
          if (isTucked) restoreApp(app.id);
          else tuckApp(app.id);
        });
        row.appendChild(btn);
        card.appendChild(row);
      });

    } else if (state.settingsTab === 'ignore') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? '忽略的应用（不显示也不隐藏）' : 'Ignored Apps (Never Shown or Hidden)'}</h4>
        <div class="pref-card" id="prefIgnoreCard"></div>
        <div class="skel-note" style="border:0;padding:0 4px;">${zh ? '适合排除已在应用内关闭菜单栏图标但仍被系统检测的程序；原生客户端支持左右双栏拖拽与 + 选取任意 .app。' : 'Exclude apps you do not want Niche to manage; native app adds dual-column drag-and-drop and a + .app picker.'}</div>
      `;
      const card = $('#prefIgnoreCard', content);
      SIM_APPS.forEach((app) => {
        const isIgnored = state.ignoredIds.has(app.id);
        const row = document.createElement('div');
        row.className = 'pref-row';
        row.innerHTML = `
          <span style="display:inline-flex;align-items:center;gap:9px;opacity:${isIgnored ? '0.52' : '1'};">
            <img src="${app.icon}" width="20" height="20" style="border-radius:5px" alt="" />
            <span class="pref-row-title">${appLabel(app)}</span>
          </span>
        `;
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'copy-pill';
        btn.style.cssText = isIgnored
          ? 'background:#0071e3;color:#fff;font-size:11px;padding:4px 10px;'
          : 'background:var(--surface-tint);color:var(--ink);font-size:11px;padding:4px 10px;';
        btn.textContent = isIgnored ? (zh ? '移出忽略' : 'Unignore') : (zh ? '忽略' : 'Ignore');
        btn.addEventListener('click', () => {
          if (isIgnored) state.ignoredIds.delete(app.id);
          else state.ignoredIds.add(app.id);
          renderSimulatedDesktop();
          renderSimSettingsTab();
        });
        row.appendChild(btn);
        card.appendChild(row);
      });

    } else if (state.settingsTab === 'permissions') {
      content.innerHTML = `
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title" style="color:#1f9d55;">● ${zh ? '核心权限已就绪' : 'Core Permissions Ready'}</span>
              <span class="pref-row-sub">${zh ? '零鼠标模拟隐藏、⌘ 拖入自动弹框与就地菜单展开均已激活。' : 'Zero-simulation hiding, ⌘+Drag auto-open, and in-place menus are active.'}</span>
            </div>
          </div>
        </div>
        <h4 class="pref-sec-title">${zh ? '系统权限' : 'System Permissions'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '辅助功能' : 'Accessibility'}</span>
              <span class="pref-row-sub">${zh ? '发现顶栏图标、⌘ 拖入自动弹框与就地展开菜单' : 'Discovers menu bar items, ⌘+Drag & in-place menus'}</span>
            </div>
            <span class="perm-ok-pill">${zh ? '已授权' : 'Granted'}</span>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '原生隐藏权限' : 'Native Hide Access'}</span>
              <span class="pref-row-sub">${zh ? 'macOS 27 原生按应用隐藏，零鼠标打扰' : 'Per-app native hiding on macOS 27+'}</span>
            </div>
            <span class="perm-ok-pill">${zh ? '已就绪' : 'Ready'}</span>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '屏幕录制' : 'Screen Recording'}</span>
              <span class="pref-row-sub">${zh ? '仅清透玻璃自适应文字配色需要，可选' : 'Optional — adapts glass text contrast'}</span>
            </div>
            <span class="perm-ok-pill">${zh ? '可选' : 'Optional'}</span>
          </div>
        </div>
      `;
    } else {
      content.innerHTML = `
        <div class="pref-card">
          <div class="pref-row" style="padding:14px;">
            <span style="display:inline-flex;align-items:center;gap:12px;">
              <img src="assets/icon.png" width="44" height="44" alt="" />
              <span class="pref-row-text">
                <span class="pref-row-title" style="font-size:15px;font-weight:700;">Niche</span>
                <span class="pref-row-sub">${zh ? '版本' : 'Version'} <span class="release-version-text">${FALLBACK_RELEASE.version}</span> · Pure AppKit · Swift 6</span>
              </span>
            </span>
            <span class="perm-ok-pill">${zh ? '已是最新' : 'Up to date'}</span>
          </div>
          <div class="pref-skeleton-row">
            <div class="skel-lines">
              <div class="skel-bar" style="width:46%"></div>
              <div class="skel-bar" style="width:72%;height:7px;opacity:0.7"></div>
            </div>
            <div class="skel-pill" style="width:62px;border-radius:6px"></div>
          </div>
          <div class="skel-note">${zh ? '自动检查 GitHub Releases、SHA-256 校验与原子更新在原生应用中可用' : 'Automatic GitHub Release checks, SHA-256 verification & atomic swap run in the native app'}</div>
        </div>
      `;
    }
  }

  function setSettingsOpen(open) {
    state.settingsOpen = open;
    const win = $('#simSettings');
    if (win) win.hidden = !open;
    if (open) renderSimSettingsTab();
  }

  // Draggable Settings Window by titlebar (just like real macOS!)
  function initDraggableSettingsWindow() {
    const handle = $('#simPrefDragHandle');
    const win = $('#simSettings');
    const stage = $('#macScreen');
    if (!handle || !win || !stage) return;

    let moving = false, sx = 0, sy = 0, origL = 28, origT = 48;
    handle.addEventListener('pointerdown', (e) => {
      if (window.innerWidth <= 680 || e.target.closest('button')) return;
      moving = true;
      sx = e.clientX;
      sy = e.clientY;
      origL = win.offsetLeft;
      origT = win.offsetTop;
      handle.setPointerCapture(e.pointerId);
    });
    handle.addEventListener('pointermove', (e) => {
      if (!moving) return;
      const maxL = Math.max(8, stage.clientWidth - win.offsetWidth - 8);
      const maxT = Math.max(36, stage.clientHeight - win.offsetHeight - 16);
      const nl = Math.max(8, Math.min(maxL, origL + (e.clientX - sx)));
      const nt = Math.max(36, Math.min(maxT, origT + (e.clientY - sy)));
      win.style.left = `${nl}px`;
      win.style.top = `${nt}px`;
    });
    handle.addEventListener('pointerup', () => { moving = false; });
  }

  // Clipboard helper
  async function copyText(text, btn) {
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        await navigator.clipboard.writeText(text);
      } else {
        const ta = document.createElement('textarea');
        ta.value = text;
        ta.style.position = 'fixed';
        ta.style.opacity = '0';
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        ta.remove();
      }
      const live = $('#copyLiveStatus');
      if (live) live.textContent = t('gk.copied');
      if (btn && btn.classList.contains('copy-pill')) {
        const sp = btn.querySelector('span');
        if (sp) sp.textContent = t('gk.copied');
        clearTimeout(btn._tm);
        btn._tm = setTimeout(() => { if (sp) sp.textContent = t('gk.copy'); }, 1700);
      } else if (btn) {
        const orig = btn.textContent;
        btn.textContent = `✓ ${t('gk.copied')}`;
        clearTimeout(btn._tm);
        btn._tm = setTimeout(() => { btn.textContent = orig; }, 1600);
      }
    } catch (e) {}
  }

  // Semantic version comparison so cached/older payloads NEVER downgrade Latest Release
  let activeReleaseVersion = FALLBACK_RELEASE.version;
  const activeReleaseUrls = {
    github: FALLBACK_RELEASE.dmgUrl,
    mirror: FALLBACK_RELEASE.mirrorDmgUrl
  };

  function parseSemver(tag) {
    const clean = String(tag || '').trim().replace(/^v/i, '').split('-')[0];
    const parts = clean.split('.').map((n) => parseInt(n, 10) || 0);
    return [parts[0] || 0, parts[1] || 0, parts[2] || 0];
  }

  function compareSemver(a, b) {
    const pa = parseSemver(a);
    const pb = parseSemver(b);
    for (let i = 0; i < 3; i += 1) {
      if (pa[i] !== pb[i]) return pa[i] - pb[i];
    }
    return 0;
  }

  // Live GitHub Latest Release Hydration (same-origin release.json + GitHub API, never downgrades!)
  function applyReleaseData(data) {
    if (!data || !data.version) return;
    if (compareSemver(data.version, activeReleaseVersion) < 0) return;
    activeReleaseVersion = data.version;

    $$('.release-version-text').forEach((el) => { el.textContent = data.version; });
    if (data.sizeText) {
      $$('.release-size-text').forEach((el) => { el.textContent = data.sizeText; });
    }
    if (data.dmgUrl) activeReleaseUrls.github = data.dmgUrl;
    if (data.mirrorDmgUrl) activeReleaseUrls.mirror = data.mirrorDmgUrl;
    applyDownloadRouting();
    const shaEl = $('#releaseSha');
    if (shaEl && data.sha256) shaEl.textContent = data.sha256;
  }

  async function hydrateLatestRelease() {
    // Clear legacy cache key that could hold pre-v0.2.0 metadata
    try { sessionStorage.removeItem('niche-latest-release-v3'); } catch (e) {}
    applyReleaseData(FALLBACK_RELEASE);

    // 1. Primary: same-origin release.json synced automatically by GitHub Actions on every Release (zero rate limit!)
    try {
      const localRes = await fetch(`./release.json?t=${Math.floor(Date.now() / 60000)}`, { cache: 'no-store' });
      if (localRes.ok) {
        const localData = await localRes.json();
        if (localData && localData.version && localData.dmgUrl) {
          applyReleaseData(localData);
        }
      }
    } catch (e) {}

    // 2. Secondary: live GitHub Releases API in case a brand-new release was published seconds ago
    try {
      const res = await fetch('https://api.github.com/repos/zzephyrxx/Niche/releases/latest', {
        headers: { Accept: 'application/vnd.github+json' },
        cache: 'no-store'
      });
      if (!res.ok) return;
      const json = await res.json();
      const assets = Array.isArray(json.assets) ? json.assets : [];
      const dmg = assets.find((a) => /\.dmg$/i.test(a.name || '')) || assets[0];
      if (!dmg) return;

      const sizeText = dmg.size ? `${(dmg.size / (1024 * 1024)).toFixed(1)} MB` : '';
      const sha256 = (typeof dmg.digest === 'string' && dmg.digest.startsWith('sha256:'))
        ? dmg.digest.slice(7)
        : '';

      applyReleaseData({
        version: json.tag_name,
        dmgUrl: dmg.browser_download_url,
        sizeText,
        sha256
      });
    } catch (e) {}
  }

  function initMotion() {
    const header = $('#siteHeader');
    const wp = $('#macWallpaper');
    const screen = $('#macScreen');
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    function onScroll() {
      const y = window.scrollY || 0;
      if (header) header.classList.toggle('is-scrolled', y > 18);
      if (!reduced && wp && screen) {
        const rect = screen.getBoundingClientRect();
        const vh = window.innerHeight || 900;
        if (rect.bottom > 0 && rect.top < vh) {
          const progress = (rect.top + rect.height / 2 - vh / 2) / vh;
          wp.style.transform = `translate3d(0, ${(progress * -28).toFixed(1)}px, 0)`;
        }
      }
    }
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();

    if ('IntersectionObserver' in window && !reduced) {
      const io = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            if (entry.isIntersecting) {
              entry.target.classList.add('is-visible');
              io.unobserve(entry.target);
            }
          });
        },
        { threshold: 0.04, rootMargin: '0px 0px 80px 0px' }
      );
      $$('.reveal').forEach((el, idx) => {
        el.style.transitionDelay = `${(idx % 4) * 35}ms`;
        io.observe(el);
      });
    } else {
      $$('.reveal').forEach((el) => el.classList.add('is-visible'));
    }
  }

  function formatStarCount(n) {
    const num = Number(n);
    if (!Number.isFinite(num) || num < 0) return '2';
    if (num >= 1000) return `${(num / 1000).toFixed(1).replace(/\.0$/, '')}k`;
    return String(num);
  }

  async function hydrateGitHubStars() {
    const el = $('#githubStarCount');
    if (!el) return;
    const KEY = 'niche-gh-stars-v1';
    try {
      const raw = sessionStorage.getItem(KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Date.now() - parsed.ts < 10 * 60 * 1000 && typeof parsed.stars === 'number') {
          el.textContent = formatStarCount(parsed.stars);
          return;
        }
      }
    } catch (e) {}

    try {
      const res = await fetch('https://api.github.com/repos/zzephyrxx/Niche', {
        headers: { Accept: 'application/vnd.github+json' }
      });
      if (!res.ok) return;
      const json = await res.json();
      if (typeof json.stargazers_count === 'number') {
        el.textContent = formatStarCount(json.stargazers_count);
        try { sessionStorage.setItem(KEY, JSON.stringify({ ts: Date.now(), stars: json.stargazers_count })); } catch (e) {}
      }
    } catch (e) {}
  }

  function applyDownloadRouting() {
    const useCN = Boolean(state.isChinaIP && activeReleaseUrls.mirror);
    const primaryHref = useCN ? activeReleaseUrls.mirror : activeReleaseUrls.github;
    const primaryEvent = useCN ? 'download-mirror' : 'download-github';

    [
      { btn: '#heroDownloadBtn', lbl: '#heroDownloadLabel', key: useCN ? 'hero.ctaCn' : 'hero.cta' },
      { btn: '#cardDownloadBtn', lbl: '#cardDownloadLabel', key: useCN ? 'download.buttonCn' : 'download.button' },
      { btn: '#footerDownloadBtn', lbl: '#footerDownloadLabel', key: useCN ? 'hero.ctaCn' : 'hero.cta' }
    ].forEach(({ btn, lbl, key }) => {
      const a = $(btn);
      if (a) {
        if (primaryHref) a.href = primaryHref;
        a.setAttribute('data-umami-event', primaryEvent);
        if (useCN) a.setAttribute('download', '');
        else a.removeAttribute('download');
      }
      const sp = $(lbl);
      if (sp) sp.textContent = t(key);
    });

    ['#heroGithubAlt', '#cardGithubAlt', '#footerGithubAlt'].forEach((id) => {
      const a = $(id);
      if (a && activeReleaseUrls.github) a.href = activeReleaseUrls.github;
    });

    ['#heroAltSource', '#cardAltSource', '#footerAltSource'].forEach((id) => {
      const el = $(id);
      if (el) el.hidden = !useCN;
    });
  }

  async function hydrateChinaMirrorVisibility() {
    const CACHE_KEY = 'niche-geo-cn-v2';
    try {
      const cached = sessionStorage.getItem(CACHE_KEY);
      if (cached === '1') {
        state.isChinaIP = true;
        applyDownloadRouting();
      }
    } catch (e) {}

    const host = (location.hostname || '').toLowerCase();
    const geoUrl = host.endsWith('zephyrxx.top')
      ? '/api/geo'
      : 'https://niche.zephyrxx.top/api/geo';
    try {
      const res = await fetch(geoUrl, { cache: 'no-store' });
      if (!res.ok) return;
      const data = await res.json();
      const isCN = Boolean(data && (data.isCN === true || String(data.country || '').toUpperCase() === 'CN'));
      state.isChinaIP = isCN;
      applyDownloadRouting();
      try { sessionStorage.setItem(CACHE_KEY, isCN ? '1' : '0'); } catch (e) {}
    } catch (e) {
      // Keep default GitHub routing on network failure
    }
  }

  function init() {
    applyLanguage(state.lang);
    applyTheme(state.theme);
    updateClock();
    setInterval(updateClock, 30000);
    hydrateLatestRelease();
    hydrateChinaMirrorVisibility();
    hydrateGitHubStars();
    initMotion();
    initDraggableSettingsWindow();

    window.addEventListener('resize', alignArrow);
    window.addEventListener('pointermove', onGlobalPointerMove);
    window.addEventListener('pointerup', onGlobalPointerUp);

    $$('.lang-btn').forEach((b) => b.addEventListener('click', () => applyLanguage(b.dataset.langChoice)));
    $('#langToggle')?.addEventListener('click', () => applyLanguage(state.lang === 'zh' ? 'en' : 'zh'));
    $('#themeToggle')?.addEventListener('click', () => applyTheme(state.theme === 'dark' ? 'light' : 'dark'));

    // More Apps popover menu
    const worksTrigger = $('#worksTrigger');
    const worksPopover = $('#worksPopover');
    const worksMenu = $('#worksMenu');
    const worksDecklyItem = $('#worksDecklyItem');
    let worksCloseTimer = null;

    function setWorksOpen(open) {
      if (!worksTrigger || !worksPopover) return;
      clearTimeout(worksCloseTimer);
      worksTrigger.setAttribute('aria-expanded', String(open));
      if (open) {
        worksPopover.hidden = false;
        requestAnimationFrame(() => worksPopover.classList.add('is-open'));
      } else {
        worksPopover.classList.remove('is-open');
        worksDecklyItem?.classList.remove('is-tip-open');
        worksCloseTimer = setTimeout(() => {
          if (worksTrigger.getAttribute('aria-expanded') === 'false') {
            worksPopover.hidden = true;
          }
        }, 200);
      }
    }

    if (worksTrigger && worksPopover) {
      worksTrigger.addEventListener('click', (e) => {
        e.stopPropagation();
        const isOpen = worksTrigger.getAttribute('aria-expanded') === 'true';
        setWorksOpen(!isOpen);
      });
      worksPopover.addEventListener('click', (e) => e.stopPropagation());
    }

    if (worksDecklyItem) {
      let tipTimer = null;
      worksDecklyItem.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        worksDecklyItem.classList.add('is-tip-open');
        clearTimeout(tipTimer);
        tipTimer = setTimeout(() => worksDecklyItem.classList.remove('is-tip-open'), 2200);
      });
    }

    // Niche menu bar trigger (click + hover-open with v0.3.0 configurable delay!)
    const trigger = $('#nicheTrigger');
    if (trigger) {
      let hoverTimer = null;
      trigger.addEventListener('click', (e) => {
        e.stopPropagation();
        clearTimeout(hoverTimer);
        setPanelOpen(!state.panelOpen);
      });
      trigger.addEventListener('mouseenter', () => {
        if (state.hoverOpen && !state.panelOpen) {
          clearTimeout(hoverTimer);
          hoverTimer = setTimeout(() => setPanelOpen(true), state.hoverDelayMs);
        }
      });
      trigger.addEventListener('mouseleave', () => clearTimeout(hoverTimer));
    }

    // v0.4.0 Header Responsive Update Pill click
    $('#npUpdatePill')?.addEventListener('click', (e) => {
      e.stopPropagation();
      closeMirroredMenu();
      state.updateSheetOpen = !state.updateSheetOpen;
      renderUpdateIndicator();
    });
    $('#npUpdateSheet')?.addEventListener('click', (e) => e.stopPropagation());

    // Dock quick 4-material cycler (v0.3.0)
    $('#dockMaterialBtn')?.addEventListener('click', (e) => {
      e.stopPropagation();
      const order = ['system', 'paper', 'glass', 'solid'];
      const nextIdx = (order.indexOf(state.material) + 1) % order.length;
      state.material = order[nextIdx];
      renderSimulatedDesktop();
      if (state.settingsOpen && state.settingsTab === 'appearance') renderSimSettingsTab();
    });

    $('#dockNicheBtn')?.addEventListener('click', (e) => {
      e.stopPropagation();
      setPanelOpen(true);
    });

    $('#dockSettingsBtn')?.addEventListener('click', (e) => {
      e.stopPropagation();
      setSettingsOpen(!state.settingsOpen);
    });

    $('#npViewToggle')?.addEventListener('click', (e) => {
      e.stopPropagation();
      closeMirroredMenu();
      state.viewMode = state.viewMode === 'grid' ? 'list' : 'grid';
      renderSimulatedDesktop();
      if (state.settingsOpen && state.settingsTab === 'appearance') renderSimSettingsTab();
    });

    $('#npSettingsBtn')?.addEventListener('click', (e) => {
      e.stopPropagation();
      setSettingsOpen(!state.settingsOpen);
    });

    $('#closeSimSettings')?.addEventListener('click', () => setSettingsOpen(false));

    $$('.sim-tb-btn').forEach((tab) => {
      tab.addEventListener('click', (e) => {
        e.stopPropagation();
        state.settingsTab = tab.dataset.simTab;
        renderSimSettingsTab();
      });
    });

    // Cluttered Bar <-> Tuck All demo button in Dock
    $('#barModeToggleBtn')?.addEventListener('click', (e) => {
      e.stopPropagation();
      const mostlyTucked = state.tuckedOrder.length >= state.mainBarOrder.length;
      if (mostlyTucked) {
        state.mainBarOrder = SIM_APPS.map((a) => a.id);
        state.tuckedOrder = [];
        setPanelOpen(false);
      } else {
        state.tuckedOrder = SIM_APPS.slice(0, 10).map((a) => a.id);
        state.mainBarOrder = SIM_APPS.slice(10).map((a) => a.id);
        setPanelOpen(true);
      }
      renderSimulatedDesktop();
      if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
    });

    // DMG DRAG demo animation
    const dragBtn = $('#dmgDragDemoBtn');
    const dmgStage = $('#dmgStage');
    if (dragBtn && dmgStage) {
      dragBtn.addEventListener('click', () => {
        dmgStage.classList.add('is-dragging');
        clearTimeout(dragBtn._t);
        dragBtn._t = setTimeout(() => dmgStage.classList.remove('is-dragging'), 1400);
      });
    }

    $('#copyPrimaryCmd')?.addEventListener('click', () => {
      const code = $('#xattrCmd');
      if (code) copyText(code.textContent.trim(), $('#copyPrimaryCmd'));
    });

    $('#copySudoCmd')?.addEventListener('click', () => {
      copyText($('#copySudoCmd').dataset.copyText || '', $('#copySudoCmd'));
    });

    document.addEventListener('click', (e) => {
      closeMirroredMenu();
      if (state.updateSheetOpen) {
        state.updateSheetOpen = false;
        renderUpdateIndicator();
      }
      if (worksMenu && !worksMenu.contains(e.target)) {
        setWorksOpen(false);
      }
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (worksTrigger && worksTrigger.getAttribute('aria-expanded') === 'true') setWorksOpen(false);
        else if (state.activeMenuApp) closeMirroredMenu();
        else if (state.settingsOpen) setSettingsOpen(false);
        else if (state.panelOpen) setPanelOpen(false);
      }
      if (state.settingsOpen && e.metaKey) {
        const tabs = ['general', 'appearance', 'organize', 'ignore', 'permissions', 'about'];
        const idx = Number(e.key) - 1;
        if (idx >= 0 && idx < tabs.length) {
          e.preventDefault();
          state.settingsTab = tabs[idx];
          renderSimSettingsTab();
        }
      }
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
