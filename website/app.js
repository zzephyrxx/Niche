(() => {
  'use strict';

  const FALLBACK_RELEASE = {
    version: 'v0.2.0',
    dmgUrl: 'https://github.com/zzephyrxx/Niche/releases/download/v0.2.0/Niche-0.2.0-macOS-arm64.dmg',
    sizeText: '2.6 MB',
    sha256: 'c3f2ea31abefc7e6db22caf4c82a57640ff2673764bbeade3c1bf958c8cefb7b'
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
        { id: 'url', en: 'https://zzephyrxx.github.io/Niche/', zh: 'https://zzephyrxx.github.io/Niche/' },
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
        { id: 'cpu', en: 'CPU: 6% · RAM: 19.6 MB', zh: 'CPU: 6% · 内存: 19.6 MB' },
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
      pageTitle: 'Niche — A quiet place for your macOS menu bar',
      pageDesc: 'A quiet, restrained Niche for your always-on macOS menu bar apps. Pure AppKit, native Swift 6, macOS 15–27.',
      skip: 'Skip to content',
      'nav.features': 'Features',
      'nav.faq': 'FAQs',
      'nav.changelog': 'Releases',
      'nav.download': 'Download for Mac',
      'hero.ribbon': 'Hide the clutter. Keep the calm.',
      'hero.h1': 'A quiet Niche.<br />Now for your <mark class="hero-mark"><svg class="mark-apple" aria-hidden="true"><use href="#apple-glyph"/></svg>Mac</mark>',
      'hero.cta': 'Download for Mac',
      'hero.openSource': 'Open Source',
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
      'demo.psst': 'Psst… drag any icon between the top menu bar and Niche, drag inside to reorder, or click the gear for 6-tab Settings!',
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
      'feat.4d': '100% Pure AppKit & Swift 6. Zero Electron, zero telemetry, feather-light footprint.',
      'dmg.ribbon': 'Hide the clutter. Keep the calm.',
      'dmg.welcome': 'Welcome to Niche',
      'dmg.sub': 'Drag Niche into Applications and let your menu bar breathe again',
      'dmg.footer': 'A quiet, restrained home for your always-on menu bar apps',
      'download.button': 'Download DMG',
      'gk.title': 'Seeing "Niche is damaged / Move to Trash"?',
      'gk.desc': 'Because Niche is free and unsigned (no paid Apple Developer ID), macOS quarantines downloads. After dragging to <strong>Applications</strong>, run once in Terminal:',
      'gk.copy': 'Copy',
      'gk.copied': 'Copied',
      'gk.fallback': 'Permission denied? Click to copy sudo command',
      'privacy.title': 'Private by architecture.',
      'privacy.subtitle': '100% local-first. Zero telemetry, zero analytics, zero cloud uploads.',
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
      'footer.req': 'macOS 15 Sequoia or later · MIT License'
    },
    zh: {
      pageTitle: 'Niche — 给菜单栏应用，一方安静克制的壁龛',
      pageDesc: '极致轻量、纯原生 AppKit 打造的 macOS 菜单栏收纳与隐藏工具（支持 macOS 15 Sequoia – macOS 27 Golden Gate）。',
      skip: '跳至正文',
      'nav.features': '核心特性',
      'nav.faq': '常见问题',
      'nav.changelog': '版本发布',
      'nav.download': '下载 Mac 版',
      'hero.ribbon': '藏起杂乱，保留从容。',
      'hero.h1': '安静克制的壁龛，<br />献给你的 <mark class="hero-mark"><svg class="mark-apple" aria-hidden="true"><use href="#apple-glyph"/></svg>Mac</mark>',
      'hero.cta': '下载 Mac 版',
      'hero.openSource': '免费开源',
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
      'demo.psst': '真实可拖拽！按住顶栏图标直接拖进壁龛，或在壁龛内自由拖拽排序、向下拖出放回顶栏，点齿轮体验 6 页真实设置。',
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
      'feat.2d': '告别多余分隔符与刘海裁切；收纳后依然可在壁龛与顶栏看到未读红点提醒。',
      'feat.3t': '实时腾位拖拽与忽略',
      'feat.3d': '拖拽排序实时预览空位，支持独立「忽略」页排除无关应用，点击更安静稳妥。',
      'feat.4t': '纯原生应用',
      'feat.4d': '100% 纯 AppKit + Swift 6 打造，无 Electron 负担、无任何数据埋点，轻盈克制。',
      'dmg.ribbon': '藏起杂乱，保留从容。',
      'dmg.welcome': '欢迎使用 Niche',
      'dmg.sub': '拖动左侧图标到 Applications，让菜单栏重回呼吸感',
      'dmg.footer': '给常驻后台的菜单栏应用，一方安静克制的壁龛',
      'download.button': '下载 DMG 安装包',
      'gk.title': '首次打开提示「已损坏，应移到废纸篓」？',
      'gk.desc': '因开源免费分发暂未购买付费 Apple Developer ID 公证证书，macOS 会为下载镜像添加隔离标记。拖入 <strong>Applications（应用程序）</strong> 后在终端运行一次即可：',
      'gk.copy': '一键复制',
      'gk.copied': '已复制',
      'gk.fallback': '如提示权限不足，点击复制管理员命令',
      'privacy.title': '从架构起，本地优先。',
      'privacy.subtitle': '100% 本机运行，无任何统计、埋点或数据上传。',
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
      'faq.q3': '更新版本后点击壁龛图标无响应怎么办？',
      'faq.a3': '临时签名更新后代码哈希变化，在 <strong>Niche 设置 → 权限</strong> 重新勾选一次「辅助功能」即可恢复。',
      'faq.q4': '支持 Intel 芯片的 Mac 吗？',
      'faq.a4': '预编译 DMG 面向 Apple Silicon（<code>arm64</code>）。Intel 用户可用 Swift 6 运行 <code>./Scripts/build-dmg.sh</code> 从源码秒级构建。',
      'footer.req': '支持 macOS 15 Sequoia 及更高版本 · MIT 开源协议'
    }
  };

  const state = {
    lang: document.documentElement.getAttribute('lang') === 'zh-CN' ? 'zh' : 'en',
    theme: document.documentElement.getAttribute('data-theme') || 'light',
    panelOpen: true,
    viewMode: 'grid', // 'grid' | 'list'
    gridCols: '5',    // '3' | '4' | '5' | 'single'
    borderEnabled: true,
    shadowEnabled: true,
    showMainBarStrip: true,
    showBadges: true,
    hoverOpen: false,
    autoCollapse: false,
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
      if (key === 'hero.h1' || key === 'gk.desc' || key.startsWith('faq.a')) {
        el.innerHTML = val;
      } else {
        el.textContent = val;
      }
    });

    $$('.lang-btn').forEach((btn) => {
      btn.setAttribute('aria-pressed', String(btn.dataset.langChoice === state.lang));
    });

    renderSimulatedDesktop();
    if (state.settingsOpen) renderSimSettingsTab();
    updateClock();
    try { localStorage.setItem('niche-lang', state.lang); } catch (e) {}
  }

  function applyTheme(theme) {
    state.theme = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', state.theme);
    try { localStorage.setItem('niche-theme', state.theme); } catch (e) {}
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
            ? `↓ 拖到此处松手，收纳「${app.zh}」到壁龛`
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
          ? (state.lang === 'zh' ? `✓ 松手即可收纳「${app.zh}」到壁龛` : `✓ Release to tuck ${app.en}`)
          : (state.lang === 'zh' ? `↓ 拖到此处松手，收纳「${app.zh}」到壁龛` : `↓ Drop here to tuck ${app.en}`);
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
          ? `拖动「${app.zh}」到 Niche 壁龛即可收纳`
          : `Drag ${app.en} into Niche to tuck`;
        btn.innerHTML = `<img src="${app.icon}" alt="${appLabel(app)}" draggable="false" />`;
        btn.addEventListener('pointerdown', (e) => beginDragTracking(e, app.id, 'menubar', btn));
        liveWrap.appendChild(btn);
      });
    }

    // 2. Dock clutter/tidy toggle
    const toggleBtn = $('#barModeToggleBtn');
    if (toggleBtn) {
      const sp = toggleBtn.querySelector('span');
      const mostlyTucked = tucked.length >= visible.length;
      if (sp) sp.textContent = mostlyTucked ? t('demo.toggleClutter') : t('demo.toggleTidy');
    }

    // 3. Niche panel attributes & count
    const panel = $('#nichePanel');
    const body = $('#npBody');
    if (!panel || !body) return;

    panel.setAttribute('data-view', state.viewMode);
    panel.setAttribute('data-cols', state.gridCols);
    panel.setAttribute('data-border', state.borderEnabled ? 'on' : 'off');
    panel.setAttribute('data-shadow', state.shadowEnabled ? 'on' : 'off');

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

        const img = document.createElement('img');
        img.src = app.icon;
        img.alt = appLabel(app);
        img.className = 'np-tile-img';
        img.draggable = false;
        btn.appendChild(img);

        if (app.id === 'input' && app.badge) {
          const b = document.createElement('span');
          b.className = 'np-tile-badge';
          b.textContent = app.badge;
          btn.appendChild(b);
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
        chip.innerHTML = `<img src="${app.icon}" alt="${appLabel(app)}" draggable="false" />`;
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
    $$('.sim-tb-btn').forEach((btn) => {
      const act = btn.dataset.simTab === state.settingsTab;
      btn.classList.toggle('is-active', act);
      btn.setAttribute('aria-selected', String(act));
    });

    if (state.settingsTab === 'general') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? '菜单栏' : 'Menu Bar'}</h4>
        <div class="pref-card">
          <div class="pref-menubar-banner">
            <div class="pref-mini-bar">
              <span style="display:inline-flex;align-items:center;gap:6px;"><svg width="10" height="12"><use href="#apple-glyph"/></svg> Finder</span>
              <span style="display:inline-flex;align-items:center;gap:10px;">
                <span class="pref-mini-pill"><span class="glyph-mask" id="prefBannerGlyph" style="--glyph-url: url('assets/icons/${state.activeGlyph}')"></span></span>
                <span>18:20</span>
              </span>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '图标样式' : 'Icon Style'}</span>
              <span class="pref-row-sub">${zh ? '选择显示在顶部菜单栏的 Niche 图标（实时生效）' : 'Choose the Niche emblem shown in the menu bar (live)'}</span>
            </div>
          </div>
          <div class="pref-logo-row" id="prefLogoRow"></div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '图标颜色' : 'Icon Color'}</span>
              <span class="pref-row-sub">${zh ? '单色随系统自动反转，也可自定义纯色或渐变' : 'Adapts to macOS menu bar or uses custom color'}</span>
            </div>
            <div class="mac-seg" id="prefColorSeg">
              <button type="button" data-cm="mono" class="${state.logoColorMode === 'mono' ? 'is-active' : ''}">${zh ? '单色' : 'Mono'}</button>
              <button type="button" data-cm="solid" class="${state.logoColorMode === 'solid' ? 'is-active' : ''}">${zh ? '纯色' : 'Solid'}</button>
              <button type="button" data-cm="gradient" class="${state.logoColorMode === 'gradient' ? 'is-active' : ''}">${zh ? '渐变' : 'Gradient'}</button>
            </div>
          </div>
          ${state.logoColorMode !== 'mono' ? '<div class="pref-swatches" id="prefSwatches"></div>' : ''}
        </div>

        <h4 class="pref-sec-title">${zh ? '唤出与交互' : 'Trigger & Interaction'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '悬停自动展开壁龛' : 'Open Niche on Hover'}</span>
              <span class="pref-row-sub">${zh ? '鼠标停留在顶栏 Niche 图标上静默展开' : 'Hover the Niche menu bar icon to reveal quietly'}</span>
            </div>
            <button type="button" class="mac-switch" id="swHoverOpen" role="switch" aria-checked="${state.hoverOpen}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '点击图标后自动收起' : 'Auto-Collapse After Click'}</span>
              <span class="pref-row-sub">${zh ? '关闭后壁龛保持常开，适合连续操作多个后台应用' : 'Keep open when disabled for multiple interactions'}</span>
            </div>
            <button type="button" class="mac-switch" id="swAutoCollapse" role="switch" aria-checked="${state.autoCollapse}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '透出隐藏应用未读红点' : 'Show Hidden App Badges'}</span>
              <span class="pref-row-sub">${zh ? '收纳后仍显示未读红点数字，并在顶栏叠加细微提示红点' : 'Display unread badges on tucked icons & menu bar dot'}</span>
            </div>
            <button type="button" class="mac-switch" id="swShowBadges" role="switch" aria-checked="${state.showBadges}"></button>
          </div>
        </div>

        <h4 class="pref-sec-title">${zh ? '系统与启动' : 'System & Startup'}</h4>
        <div class="pref-card">
          <div class="pref-skeleton-row">
            <div class="skel-lines">
              <div class="skel-bar" style="width:44%"></div>
              <div class="skel-bar" style="width:68%;height:7px;opacity:0.7"></div>
            </div>
            <div class="skel-pill"></div>
          </div>
          <div class="skel-note">${zh ? '登录自启、触控板轻滑手势与全局快捷键在 macOS 客户端中提供' : 'Launch at Login, menu bar scroll gesture & hotkeys are available in the native macOS app'}</div>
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

      $('#swHoverOpen', content)?.addEventListener('click', () => {
        state.hoverOpen = !state.hoverOpen;
        renderSimSettingsTab();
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
      applyGlyphStyle();

    } else if (state.settingsTab === 'appearance') {
      content.innerHTML = `
        <h4 class="pref-sec-title">${zh ? '悬浮壁龛' : 'Floating Panel'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '细腻描边边框' : 'Hairline Rim Border'}</span>
              <span class="pref-row-sub">${zh ? '沿圆角与顶部三角箭头连续勾勒 0.5pt 光学轮廓' : 'Traces a continuous 0.5pt edge along panel & arrow'}</span>
            </div>
            <button type="button" class="mac-switch" id="swBorder" role="switch" aria-checked="${state.borderEnabled}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '柔和圆角阴影' : 'Soft Drop Shadow'}</span>
              <span class="pref-row-sub">${zh ? '贴合面板与箭头轮廓的外廓悬浮阴影' : 'Soft exterior shadow matching the popover silhouette'}</span>
            </div>
            <button type="button" class="mac-switch" id="swShadow" role="switch" aria-checked="${state.shadowEnabled}"></button>
          </div>
          <div class="pref-skeleton-row">
            <div class="skel-lines">
              <div class="skel-bar" style="width:38%"></div>
              <div class="skel-bar" style="width:62%;height:7px;opacity:0.7"></div>
            </div>
            <div class="skel-pill" style="width:76px;border-radius:6px"></div>
          </div>
          <div class="skel-note">${zh ? '原生 NSGlassEffectView 材质联动在 macOS 26/27 上自动同步系统强度' : 'Native NSGlassEffectView material syncs automatically on macOS 26/27'}</div>
        </div>

        <h4 class="pref-sec-title">${zh ? '排版与模块' : 'Layout & Modules'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '网格列数' : 'Grid Columns'}</span>
              <span class="pref-row-sub">${zh ? '实时调整右侧壁龛面板宽度与排列' : 'Adjusts panel width and columns live'}</span>
            </div>
            <div class="mac-seg" id="prefColsSeg">
              <button type="button" data-cols="3" class="${state.gridCols === '3' ? 'is-active' : ''}">3</button>
              <button type="button" data-cols="4" class="${state.gridCols === '4' ? 'is-active' : ''}">4</button>
              <button type="button" data-cols="5" class="${state.gridCols === '5' ? 'is-active' : ''}">5</button>
              <button type="button" data-cols="single" class="${state.gridCols === 'single' ? 'is-active' : ''}">${zh ? '单行' : 'Row'}</button>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '显示应用名称' : 'Show App Names'}</span>
              <span class="pref-row-sub">${zh ? '切换为单列名称列表视图' : 'Switches Niche to single-column list'}</span>
            </div>
            <button type="button" class="mac-switch" id="swListMode" role="switch" aria-checked="${state.viewMode === 'list'}"></button>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '底部「主菜单栏」快拖区' : 'Bottom "Main Menu Bar" Strip'}</span>
              <span class="pref-row-sub">${zh ? '在壁龛内展示可见主栏图标，支持上下互拖收纳' : 'Shows visible top-bar apps inside Niche for quick drag'}</span>
            </div>
            <button type="button" class="mac-switch" id="swMainStrip" role="switch" aria-checked="${state.showMainBarStrip}"></button>
          </div>
        </div>
      `;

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
        <h4 class="pref-sec-title">${zh ? '顶栏与壁龛收纳状态（实时同步）' : 'Tucked & Menu Bar Items (Live)'}</h4>
        <div class="pref-card" id="prefOrgCard"></div>
        <h4 class="pref-sec-title">${zh ? '快捷操作' : 'Quick Gestures'}</h4>
        <div class="pref-card">
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '⌘ + 拖动顶栏图标' : '⌘ + Drag from Menu Bar'}</span>
              <span class="pref-row-sub">${zh ? 'Niche 自动弹出壁龛，拖入面板松手即收纳隐藏' : 'Niche opens automatically — drop into the panel to tuck'}</span>
            </div>
          </div>
          <div class="pref-row">
            <div class="pref-row-text">
              <span class="pref-row-title">${zh ? '向下拖出或右键图标' : 'Drag Out or ⌥ + Right-Click'}</span>
              <span class="pref-row-sub">${zh ? '放回顶部主菜单栏，或在壁龛内自由拖拽排序' : 'Restore to main menu bar or reorder inside Niche'}</span>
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
        btn.textContent = isTucked ? (zh ? '放回顶栏' : 'Restore') : (zh ? '收纳进壁龛' : 'Tuck');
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
                <span class="pref-row-sub">${zh ? '版本' : 'Version'} <span class="release-version-text">${FALLBACK_RELEASE.version}</span> · Pure AppKit · ~19.6 MB</span>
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
      if (e.target.closest('button')) return;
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
    ['#heroDownloadBtn', '#cardDownloadBtn', '#footerDownloadBtn'].forEach((id) => {
      const a = $(id);
      if (a && data.dmgUrl) a.href = data.dmgUrl;
    });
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

  function init() {
    applyLanguage(state.lang);
    applyTheme(state.theme);
    updateClock();
    setInterval(updateClock, 30000);
    hydrateLatestRelease();
    hydrateGitHubStars();
    initMotion();
    initDraggableSettingsWindow();

    window.addEventListener('resize', alignArrow);
    window.addEventListener('pointermove', onGlobalPointerMove);
    window.addEventListener('pointerup', onGlobalPointerUp);

    $$('.lang-btn').forEach((b) => b.addEventListener('click', () => applyLanguage(b.dataset.langChoice)));
    $('#themeToggle')?.addEventListener('click', () => applyTheme(state.theme === 'dark' ? 'light' : 'dark'));

    // Niche menu bar trigger (click + optional hover-open from Settings!)
    const trigger = $('#nicheTrigger');
    if (trigger) {
      trigger.addEventListener('click', (e) => {
        e.stopPropagation();
        setPanelOpen(!state.panelOpen);
      });
      trigger.addEventListener('mouseenter', () => {
        if (state.hoverOpen && !state.panelOpen) setPanelOpen(true);
      });
    }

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

    document.addEventListener('click', () => closeMirroredMenu());
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (state.activeMenuApp) closeMirroredMenu();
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
