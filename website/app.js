(() => {
  'use strict';

  const FALLBACK_RELEASE = {
    version: 'v0.1.1',
    dmgUrl: 'https://github.com/zzephyrxx/Niche/releases/download/v0.1.1/Niche-0.1.1-macOS-arm64.dmg',
    sizeText: '2.3 MB',
    sha256: 'd21d744914ac35765743ebce8b76d5a8e6ccf89f74737e36a8402cab21d69195'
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

  // Authentic simulated macOS menu bar utilities inside Niche
  const SIM_APPS = [
    {
      id: 'input',
      en: 'Input Method',
      zh: '输入法',
      shortBar: '拼',
      bg: 'linear-gradient(160deg, #2d313c 0%, #14161c 100%)',
      glyphType: 'text',
      glyph: '拼',
      stateKey: 'inputMode',
      menu: [
        { id: 'pinyin', badge: '拼', en: 'Pinyin — Simplified', zh: '简体拼音' },
        { id: 'abc', badge: 'A', en: 'ABC', zh: 'ABC 英文' },
        { id: 'jp', badge: 'あ', en: 'Hiragana', zh: '日文平假名' }
      ]
    },
    {
      id: 'proxy',
      en: 'Clash Verge',
      zh: 'Clash 代理',
      shortBar: '◎',
      bg: 'linear-gradient(160deg, #2b86f6 0%, #1659c7 100%)',
      svg: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M2 12h20M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/></svg>',
      stateKey: 'proxyMode',
      menu: [
        { id: 'rule', en: 'Rule Mode', zh: '规则分流' },
        { id: 'global', en: 'Global Proxy', zh: '全局代理' },
        { id: 'direct', en: 'Direct', zh: '直连模式' }
      ]
    },
    {
      id: 'capture',
      en: 'CleanShot',
      zh: '截图工具',
      shortBar: '⊞',
      bg: 'linear-gradient(160deg, #ee6b57 0%, #c73c39 100%)',
      svg: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"><path d="M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2"/><circle cx="12" cy="12" r="3"/></svg>',
      stateKey: 'captureMode',
      menu: [
        { id: 'area', en: 'Capture Area  ⇧⌘4', zh: '区域截图  ⇧⌘4' },
        { id: 'scroll', en: 'Scrolling Capture', zh: '滚动长截图' },
        { id: 'pin', en: 'Pin Screenshot', zh: '贴图到桌面' }
      ]
    },
    {
      id: 'display',
      en: 'MonitorControl',
      zh: '显示器亮度',
      shortBar: '☀',
      bg: 'linear-gradient(160deg, #f3aa3c 0%, #d77508 100%)',
      svg: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
      stateKey: 'displayMode',
      menu: [
        { id: '100', en: 'Studio Display · 100%', zh: '外接屏 · 100%' },
        { id: '75', en: 'Studio Display · 75%', zh: '外接屏 · 75%' },
        { id: '50', en: 'Studio Display · 50%', zh: '外接屏 · 50%' }
      ]
    },
    {
      id: 'clipboard',
      en: 'Paste',
      zh: '剪贴板',
      shortBar: '⎘',
      bg: 'linear-gradient(160deg, #34b580 0%, #1c8559 100%)',
      svg: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"><rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/></svg>',
      stateKey: 'clipMode',
      menu: [
        { id: 'cmd', en: 'xattr -cr /Applications/Niche.app', zh: 'xattr -cr /Applications/Niche.app' },
        { id: 'repo', en: 'github.com/zzephyrxx/Niche', zh: 'github.com/zzephyrxx/Niche' },
        { id: 'clear', en: 'Clear History', zh: '清空历史' }
      ]
    },
    {
      id: 'audio',
      en: 'SoundSource',
      zh: '音频切换',
      shortBar: '♫',
      bg: 'linear-gradient(160deg, #656e7e 0%, #3b414d 100%)',
      svg: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>',
      stateKey: 'audioMode',
      menu: [
        { id: 'airpods', en: 'AirPods Pro', zh: 'AirPods Pro' },
        { id: 'speakers', en: 'MacBook Pro Speakers', zh: 'MacBook Pro 扬声器' },
        { id: 'studio', en: 'Studio Display Audio', zh: 'Studio Display 音频' }
      ]
    }
  ];

  const I18N = {
    en: {
      pageTitle: 'Niche — A quiet alcove for your macOS menu bar',
      pageDesc: 'A quiet, restrained alcove for your always-on macOS menu bar apps. Pure AppKit, ~20 MB RAM, macOS 15–27.',
      skip: 'Skip to content',
      'nav.features': 'Features',
      'nav.faq': 'FAQs',
      'nav.changelog': 'Releases',
      'nav.download': 'Download for Mac',
      'hero.ribbon': 'Hide the clutter. Keep the calm.',
      'hero.h1': 'A quiet alcove.<br />Now for your <mark class="hero-mark"><svg class="mark-apple" viewBox="0 0 170 170" fill="currentColor" aria-hidden="true"><path d="M150.37 130.25c-2.45 5.66-5.35 10.87-8.71 15.66-4.58 6.53-8.33 11.05-11.22 13.56-4.48 4.12-9.28 6.23-14.42 6.35-3.69 0-8.14-1.05-13.32-3.18-5.19-2.12-9.97-3.17-14.34-3.17-4.58 0-9.49 1.05-14.75 3.17-5.26 2.13-9.5 3.24-12.74 3.35-4.35.13-9.13-1.9-14.34-6.08-3.69-3.03-7.61-7.82-11.77-14.37-5.93-9.26-10.72-19.99-14.37-32.19-3.65-12.2-5.48-23.81-5.48-34.82 0-12.92 3.24-23.77 9.72-32.54 6.48-8.77 14.54-13.28 24.18-13.52 4.74 0 10.33 1.48 16.79 4.44 6.45 2.96 10.6 4.47 12.44 4.53 1.45 0 6.08-1.76 13.89-5.28 7.81-3.52 14.42-5 19.83-4.44 14.66 1.18 25.67 6.95 33.03 17.32-13.11 7.95-19.56 19.08-19.35 33.39.2 11.15 4.24 20.43 12.11 27.84 5.56 5.26 12.11 8.42 19.65 9.48-1.57 4.79-3.36 9.39-5.38 13.79zM119.22 31.01c0 8.59-3.14 16.6-9.41 24.02-7.56 8.85-16.71 13.97-26.64 13.17-.13-1.05-.21-2.16-.21-3.34 0-8.24 3.59-17.07 10.77-25.24 3.43-3.94 7.79-7.21 13.09-9.82 5.3-2.61 10.32-4.05 15.05-4.3.2 1.88.35 3.72.35 5.51z"/></svg>Mac</mark>',
      'hero.cta': 'Download for Mac',
      'hero.openSource': 'Open Source',
      'demo.file': 'File',
      'demo.edit': 'Edit',
      'demo.view': 'View',
      'demo.go': 'Go',
      'demo.window': 'Window',
      'demo.ready': 'Ready',
      'demo.toggleClutter': 'Show Cluttered Bar',
      'demo.toggleTidy': 'Tuck into Niche',
      'demo.psst': "Psst… it's interactive! Click Niche, toggle Grid/List, open Settings, or click any tucked icon.",
      'sim.tabAppearance': 'Appearance',
      'sim.tabOrganize': 'Organize',
      'sim.tabPerms': 'Permissions',
      'feat.1t': 'Zero-simulation hiding',
      'feat.1d': 'Native per-app menu bar visibility on macOS 27+ with automatic macOS 15–26 fallback.',
      'feat.2t': 'One quiet icon',
      'feat.2d': 'No extra divider arrows, no notch clipping — reclaim the breathing room at the top.',
      'feat.3t': 'In-place menus',
      'feat.3d': 'Standard menus expand right under the clicked icon; ⌥+Right-click manages groups.',
      'feat.4t': 'First-class input',
      'feat.4d': 'Reads native TISInputSource glyphs directly — click once to switch input methods.',
      'feat.5t': '⌘+Drag & groups',
      'feat.5d': 'Hold ⌘ to drag icons straight from the top bar into the alcove, or drag out to restore.',
      'feat.6t': '9 built-in glyphs',
      'feat.6d': 'Pick from 9 minimalist vector emblems for your menu bar, plus Grid or List view.',
      'feat.7t': 'Verified updates',
      'feat.7d': 'Pure-Foundation GitHub Release updater with SHA-256 checksums and automatic rollback.',
      'feat.8t': '~20 MB <span class="drawn-wrap">native app<svg class="drawn-ring" viewBox="0 0 160 54" fill="none" aria-hidden="true"><path d="M12 31 C 10 11, 68 5, 118 9 C 154 12, 158 34, 134 44 C 98 54, 24 51, 9 36 C 4 30, 14 20, 32 16" stroke="currentColor" stroke-width="3.2" stroke-linecap="round"/></svg></span>',
      'feat.8d': '100% Pure AppKit & Swift 6. Zero Electron, zero telemetry, ~2.3 MB installer.',
      'dmg.ribbon': 'Hide the clutter. Keep the calm.',
      'dmg.welcome': 'Welcome to Niche',
      'dmg.sub': 'Drag Niche into Applications and let your menu bar breathe again',
      'dmg.footer': 'A quiet, restrained alcove for your always-on menu bar apps',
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
      'hero.h1': '安静克制的壁龛，<br />献给你的 <mark class="hero-mark"><svg class="mark-apple" viewBox="0 0 170 170" fill="currentColor" aria-hidden="true"><path d="M150.37 130.25c-2.45 5.66-5.35 10.87-8.71 15.66-4.58 6.53-8.33 11.05-11.22 13.56-4.48 4.12-9.28 6.23-14.42 6.35-3.69 0-8.14-1.05-13.32-3.18-5.19-2.12-9.97-3.17-14.34-3.17-4.58 0-9.49 1.05-14.75 3.17-5.26 2.13-9.5 3.24-12.74 3.35-4.35.13-9.13-1.9-14.34-6.08-3.69-3.03-7.61-7.82-11.77-14.37-5.93-9.26-10.72-19.99-14.37-32.19-3.65-12.2-5.48-23.81-5.48-34.82 0-12.92 3.24-23.77 9.72-32.54 6.48-8.77 14.54-13.28 24.18-13.52 4.74 0 10.33 1.48 16.79 4.44 6.45 2.96 10.6 4.47 12.44 4.53 1.45 0 6.08-1.76 13.89-5.28 7.81-3.52 14.42-5 19.83-4.44 14.66 1.18 25.67 6.95 33.03 17.32-13.11 7.95-19.56 19.08-19.35 33.39.2 11.15 4.24 20.43 12.11 27.84 5.56 5.26 12.11 8.42 19.65 9.48-1.57 4.79-3.36 9.39-5.38 13.79zM119.22 31.01c0 8.59-3.14 16.6-9.41 24.02-7.56 8.85-16.71 13.97-26.64 13.17-.13-1.05-.21-2.16-.21-3.34 0-8.24 3.59-17.07 10.77-25.24 3.43-3.94 7.79-7.21 13.09-9.82 5.3-2.61 10.32-4.05 15.05-4.3.2 1.88.35 3.72.35 5.51z"/></svg>Mac</mark>',
      'hero.cta': '下载 Mac 版',
      'hero.openSource': '免费开源',
      'demo.file': '文件',
      'demo.edit': '编辑',
      'demo.view': '显示',
      'demo.go': '前往',
      'demo.window': '窗口',
      'demo.ready': '就绪',
      'demo.toggleClutter': '对比收纳前顶栏',
      'demo.toggleTidy': '一键收纳进 Niche',
      'demo.psst': '试试看，它是可交互的！点击顶栏 Niche 图标、切换网格/列表、打开偏好设置或点击任意应用。',
      'sim.tabAppearance': '外观图标',
      'sim.tabOrganize': '收纳整理',
      'sim.tabPerms': '系统权限',
      'feat.1t': '零模拟原生隐藏',
      'feat.1d': 'macOS 27+ 接入系统原生按应用隐藏配置，macOS 15–26 自动回退兼容模式。',
      'feat.2t': '顶栏唯一图标',
      'feat.2d': '无需多余 » 分隔符，彻底告别 MacBook 刘海屏裁切，让顶栏重回呼吸感。',
      'feat.3t': '就地菜单镜像',
      'feat.3d': '左/右键直接转发原应用并在图标下方展开菜单；⌥+右键管理分组。',
      'feat.4t': '原生输入法支持',
      'feat.4d': '直读系统 TISInputSource 原生图标，在壁龛内轻点即可就地切换输入法。',
      'feat.5t': '⌘ 拖拽与分组',
      'feat.5d': '按住 ⌘ 从顶栏直接拖入壁龛隐藏，拖出即可放回主菜单栏。',
      'feat.6t': '9 款内置顶栏标',
      'feat.6d': '内置 9 款极简矢量顶栏图标，支持自由切换图标网格与名称列表视图。',
      'feat.7t': 'SHA-256 自动更新',
      'feat.7d': '纯 Foundation 更新器直连 GitHub Releases，校验摘要并支持原子替换回滚。',
      'feat.8t': '约 20 MB <span class="drawn-wrap">纯原生应用<svg class="drawn-ring" viewBox="0 0 160 54" fill="none" aria-hidden="true"><path d="M12 31 C 10 11, 68 5, 118 9 C 154 12, 158 34, 134 44 C 98 54, 24 51, 9 36 C 4 30, 14 20, 32 16" stroke="currentColor" stroke-width="3.2" stroke-linecap="round"/></svg></span>',
      'feat.8d': '100% 纯 AppKit + Swift 6 构建，无 Electron、无埋点，安装包仅约 2.3 MB。',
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
    settingsOpen: false,
    settingsTab: 'appearance',
    activeGlyph: 'Niche-Peek.svg',
    activeMenuApp: null,
    tuckedIds: new Set(SIM_APPS.map((a) => a.id)),
    demoValues: {
      inputMode: 'pinyin',
      proxyMode: 'rule',
      captureMode: 'area',
      displayMode: '75',
      clipMode: 'cmd',
      audioMode: 'airpods'
    }
  };

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

  function t(key) {
    return (I18N[state.lang] && I18N[state.lang][key]) || I18N.en[key] || key;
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
      if (key === 'hero.h1' || key === 'feat.8t' || key === 'gk.desc' || key.startsWith('faq.a')) {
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

  function alignArrow() {
    const trigger = $('#nicheTrigger');
    const panel = $('#nichePanel');
    if (!trigger || !panel) return;
    const tRect = trigger.getBoundingClientRect();
    const pRect = panel.getBoundingClientRect();
    if (pRect.width <= 0) return;
    // Anchor is right-aligned; compute against final target width so Grid<->List transitions never lag
    const targetW = window.innerWidth > 680 ? (state.viewMode === 'list' ? 272 : 344) : pRect.width;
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

  function setGlyph(file) {
    state.activeGlyph = file;
    const url = `url('assets/icons/${file}')`;
    const mb = $('#menubarGlyph');
    const hd = $('#panelHeaderGlyph');
    if (mb) mb.style.setProperty('--glyph-url', url);
    if (hd) hd.style.setProperty('--glyph-url', url);
  }

  function renderSimulatedDesktop() {
    const tucked = SIM_APPS.filter((a) => state.tuckedIds.has(a.id));
    const untucked = SIM_APPS.filter((a) => !state.tuckedIds.has(a.id));

    // 1. Live untucked apps on top macOS menu bar
    const liveWrap = $('#mbLiveApps');
    if (liveWrap) {
      liveWrap.innerHTML = '';
      untucked.forEach((app) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'mb-app-status-btn';
        btn.title = state.lang === 'zh' ? `点击将「${app.zh}」收纳回 Niche` : `Click to tuck ${app.en} into Niche`;
        btn.textContent = app.id === 'input' ? app.glyph : app.shortBar;
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          state.tuckedIds.add(app.id);
          renderSimulatedDesktop();
          setFooterStatus(state.lang === 'zh' ? `已收纳「${app.zh}」` : `Tucked ${app.en}`);
          if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
        });
        liveWrap.appendChild(btn);
      });
    }

    // 2. Update clutter toggle pill in Dock
    const toggleBtn = $('#barModeToggleBtn');
    if (toggleBtn) {
      const span = toggleBtn.querySelector('span');
      const allTucked = untucked.length === 0;
      if (span) span.textContent = allTucked ? t('demo.toggleClutter') : t('demo.toggleTidy');
    }

    // 3. Update Niche panel count & grid/list body
    const countEl = $('#npCount');
    if (countEl) {
      if (state.lang === 'zh') {
        countEl.textContent = tucked.length > 0 ? `${tucked.length} 项` : '空置';
      } else {
        countEl.textContent = tucked.length === 1 ? '1 item' : `${tucked.length} items`;
      }
    }

    const panel = $('#nichePanel');
    const body = $('#npBody');
    if (!panel || !body) return;
    panel.setAttribute('data-view', state.viewMode);

    body.innerHTML = '';
    if (tucked.length === 0) {
      const empty = document.createElement('div');
      empty.style.cssText = 'grid-column: 1 / -1; text-align:center; padding: 10px 0; font-size: 12px; opacity: 0.62;';
      empty.textContent = state.lang === 'zh' ? '点击顶栏图标即可收纳进来' : 'Click any top-bar icon to tuck it here';
      body.appendChild(empty);
    } else {
      tucked.forEach((app) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'np-tile';
        btn.dataset.app = app.id;
        btn.setAttribute('role', 'listitem');

        const icon = document.createElement('span');
        icon.className = 'np-tile-icon';
        icon.style.background = app.bg;
        if (app.glyphType === 'text') {
          icon.textContent = app.glyph;
        } else {
          icon.innerHTML = app.svg;
        }

        const name = document.createElement('span');
        name.className = 'np-tile-name';
        name.textContent = state.lang === 'zh' ? app.zh : app.en;

        btn.append(icon, name);

        btn.addEventListener('mouseenter', () => {
          setFooterStatus(state.lang === 'zh' ? app.zh : app.en);
        });
        btn.addEventListener('mouseleave', () => {
          if (!state.activeMenuApp) setFooterStatus(t('demo.ready'));
        });
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          if (state.activeMenuApp === app.id) {
            closeMirroredMenu();
          } else {
            openMirroredMenu(app, btn);
          }
        });
        body.appendChild(btn);
      });
    }

    requestAnimationFrame(alignArrow);
  }

  function setFooterStatus(text) {
    const el = $('#npFooterStatus');
    if (el) el.textContent = text;
  }

  function openMirroredMenu(app, tileEl) {
    const menu = $('#mirroredMenu');
    const panel = $('#nichePanel');
    if (!menu || !panel) return;

    state.activeMenuApp = app.id;
    $$('.np-tile').forEach((el) => el.classList.toggle('is-selected', el === tileEl));

    menu.innerHTML = '';
    const curVal = state.demoValues[app.stateKey];

    app.menu.forEach((opt) => {
      const row = document.createElement('button');
      row.type = 'button';
      row.className = 'mirror-item';
      row.setAttribute('role', 'menuitem');

      const lbl = document.createElement('span');
      lbl.textContent = state.lang === 'zh' ? opt.zh : opt.en;
      const chk = document.createElement('span');
      chk.textContent = opt.id === curVal ? '✓' : '';

      row.append(lbl, chk);
      row.addEventListener('click', (e) => {
        e.stopPropagation();
        state.demoValues[app.stateKey] = opt.id;
        if (app.id === 'input' && opt.badge) {
          app.glyph = opt.badge;
          renderSimulatedDesktop();
        }
        setFooterStatus(state.lang === 'zh' ? `已切换：${opt.zh}` : `Switched: ${opt.en}`);
        closeMirroredMenu();
      });
      menu.appendChild(row);
    });

    // Divider + "Release back to top menu bar" action (real Niche management action!)
    const sep = document.createElement('div');
    sep.className = 'mirror-sep';
    menu.appendChild(sep);

    const releaseBtn = document.createElement('button');
    releaseBtn.type = 'button';
    releaseBtn.className = 'mirror-item';
    releaseBtn.textContent = state.lang === 'zh' ? '放回顶部主菜单栏' : 'Restore to Menu Bar';
    releaseBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      state.tuckedIds.delete(app.id);
      closeMirroredMenu();
      renderSimulatedDesktop();
      setFooterStatus(state.lang === 'zh' ? `已放回「${app.zh}」` : `Restored ${app.en}`);
      if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
    });
    menu.appendChild(releaseBtn);

    const tRect = tileEl.getBoundingClientRect();
    const pRect = panel.getBoundingClientRect();
    const left = Math.max(8, Math.min(pRect.width - 208, tRect.left - pRect.left - 8));
    menu.style.left = `${left}px`;
    menu.hidden = false;
  }

  // Simulated 1:1 Niche Settings Window
  function renderSimSettingsTab() {
    const content = $('#simWinContent');
    if (!content) return;

    $$('.sim-tab').forEach((tab) => {
      tab.classList.toggle('is-active', tab.dataset.simTab === state.settingsTab);
    });

    if (state.settingsTab === 'appearance') {
      const title = state.lang === 'zh' ? '顶部菜单栏图标（实时生效）' : 'Menu Bar Emblem (Live)';
      content.innerHTML = `<h4 class="sim-section-title">${title}</h4><div class="sim-glyph-grid" id="simGlyphGrid"></div>`;
      const grid = $('#simGlyphGrid', content);
      NICHE_GLYPHS.forEach((g) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = `sim-glyph-card${state.activeGlyph === g.file ? ' is-active' : ''}`;
        btn.innerHTML = `<span class="glyph-mask" style="--glyph-url: url('assets/icons/${g.file}')"></span><span>${state.lang === 'zh' ? g.zh : g.en}</span>`;
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          setGlyph(g.file);
          renderSimSettingsTab();
        });
        grid.appendChild(btn);
      });
    } else if (state.settingsTab === 'organize') {
      const title = state.lang === 'zh' ? '顶栏与壁龛收纳管理' : 'Tucked & Menu Bar Items';
      content.innerHTML = `<h4 class="sim-section-title">${title}</h4><div class="sim-org-list" id="simOrgList"></div>`;
      const list = $('#simOrgList', content);
      SIM_APPS.forEach((app) => {
        const isTucked = state.tuckedIds.has(app.id);
        const row = document.createElement('div');
        row.className = 'sim-org-row';
        row.innerHTML = `<span>${state.lang === 'zh' ? app.zh : app.en}</span>`;
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'sim-org-btn';
        btn.textContent = isTucked
          ? (state.lang === 'zh' ? '放回顶栏' : 'Restore')
          : (state.lang === 'zh' ? '收纳进壁龛' : 'Tuck');
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          if (isTucked) state.tuckedIds.delete(app.id);
          else state.tuckedIds.add(app.id);
          renderSimulatedDesktop();
          renderSimSettingsTab();
        });
        row.appendChild(btn);
        list.appendChild(row);
      });
    } else {
      const title = state.lang === 'zh' ? '系统权限状态' : 'System Permissions';
      const granted = state.lang === 'zh' ? '已授权' : 'Granted';
      const rows = [
        [state.lang === 'zh' ? '辅助功能' : 'Accessibility', granted],
        [state.lang === 'zh' ? '原生隐藏 (macOS 27+)' : 'Native Hide (macOS 27+)', granted],
        [state.lang === 'zh' ? '屏幕录制（可选）' : 'Screen Recording (Optional)', granted]
      ];
      content.innerHTML = `<h4 class="sim-section-title">${title}</h4><div class="sim-org-list">${rows
        .map(([k, v]) => `<div class="sim-org-row"><span>${k}</span><span style="color:#29b866;font-weight:700;font-size:11.5px;">● ${v}</span></div>`)
        .join('')}</div>`;
    }
  }

  function setSettingsOpen(open) {
    state.settingsOpen = open;
    const win = $('#simSettings');
    if (win) win.hidden = !open;
    if (open) renderSimSettingsTab();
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

  // Live GitHub Latest Release Hydration
  function applyReleaseData(data) {
    if (!data) return;
    $$('.release-version-text').forEach((el) => { el.textContent = data.version; });
    $$('.release-size-text').forEach((el) => { el.textContent = data.sizeText; });
    ['#heroDownloadBtn', '#cardDownloadBtn', '#footerDownloadBtn'].forEach((id) => {
      const a = $(id);
      if (a && data.dmgUrl) a.href = data.dmgUrl;
    });
    const shaEl = $('#releaseSha');
    if (shaEl && data.sha256) shaEl.textContent = data.sha256;
  }

  async function hydrateLatestRelease() {
    applyReleaseData(FALLBACK_RELEASE);
    const KEY = 'niche-latest-release-v2';
    try {
      const raw = sessionStorage.getItem(KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Date.now() - parsed.ts < 10 * 60 * 1000 && parsed.data) {
          applyReleaseData(parsed.data);
          return;
        }
      }
    } catch (e) {}

    try {
      const res = await fetch('https://api.github.com/repos/zzephyrxx/Niche/releases/latest', {
        headers: { Accept: 'application/vnd.github+json' }
      });
      if (!res.ok) return;
      const json = await res.json();
      const assets = Array.isArray(json.assets) ? json.assets : [];
      const dmg = assets.find((a) => /\.dmg$/i.test(a.name || '')) || assets[0];
      if (!dmg) return;

      const sizeText = dmg.size ? `${(dmg.size / (1024 * 1024)).toFixed(1)} MB` : FALLBACK_RELEASE.sizeText;
      const sha256 = (typeof dmg.digest === 'string' && dmg.digest.startsWith('sha256:'))
        ? dmg.digest.slice(7)
        : FALLBACK_RELEASE.sha256;

      const data = {
        version: json.tag_name || FALLBACK_RELEASE.version,
        dmgUrl: dmg.browser_download_url || FALLBACK_RELEASE.dmgUrl,
        sizeText,
        sha256
      };
      applyReleaseData(data);
      try { sessionStorage.setItem(KEY, JSON.stringify({ ts: Date.now(), data })); } catch (e) {}
    } catch (e) {}
  }

  // Scroll effects: sticky header shadow, wallpaper parallax, reveal observer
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

  function init() {
    applyLanguage(state.lang);
    applyTheme(state.theme);
    updateClock();
    setInterval(updateClock, 30000);
    hydrateLatestRelease();
    initMotion();

    window.addEventListener('resize', alignArrow);

    $$('.lang-btn').forEach((b) => b.addEventListener('click', () => applyLanguage(b.dataset.langChoice)));

    const themeBtn = $('#themeToggle');
    if (themeBtn) themeBtn.addEventListener('click', () => applyTheme(state.theme === 'dark' ? 'light' : 'dark'));

    // Simulated Niche trigger in top bar & Dock
    const trigger = $('#nicheTrigger');
    if (trigger) {
      trigger.addEventListener('click', (e) => {
        e.stopPropagation();
        setPanelOpen(!state.panelOpen);
      });
    }

    const dockNiche = $('#dockNicheBtn');
    if (dockNiche) {
      dockNiche.addEventListener('click', (e) => {
        e.stopPropagation();
        setPanelOpen(true);
      });
    }

    // Grid <-> List View Toggle inside simulated Niche panel
    const viewToggle = $('#npViewToggle');
    if (viewToggle) {
      viewToggle.addEventListener('click', (e) => {
        e.stopPropagation();
        closeMirroredMenu();
        state.viewMode = state.viewMode === 'grid' ? 'list' : 'grid';
        renderSimulatedDesktop();
      });
    }

    // Settings gear inside simulated Niche panel
    const settingsBtn = $('#npSettingsBtn');
    if (settingsBtn) {
      settingsBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        setSettingsOpen(!state.settingsOpen);
      });
    }

    const closeSim = $('#closeSimSettings');
    if (closeSim) closeSim.addEventListener('click', () => setSettingsOpen(false));

    $$('.sim-tab').forEach((tab) => {
      tab.addEventListener('click', (e) => {
        e.stopPropagation();
        state.settingsTab = tab.dataset.simTab;
        renderSimSettingsTab();
      });
    });

    // Cluttered Bar <-> Tuck into Niche demo button in Dock
    const clutterToggle = $('#barModeToggleBtn');
    if (clutterToggle) {
      clutterToggle.addEventListener('click', (e) => {
        e.stopPropagation();
        const allTucked = state.tuckedIds.size === SIM_APPS.length;
        if (allTucked) {
          state.tuckedIds.clear();
          setPanelOpen(false);
        } else {
          SIM_APPS.forEach((a) => state.tuckedIds.add(a.id));
          setPanelOpen(true);
        }
        renderSimulatedDesktop();
        if (state.settingsOpen && state.settingsTab === 'organize') renderSimSettingsTab();
      });
    }

    // Interactive DMG "DRAG ->" animation button
    const dragBtn = $('#dmgDragDemoBtn');
    const dmgStage = $('#dmgStage');
    if (dragBtn && dmgStage) {
      dragBtn.addEventListener('click', () => {
        dmgStage.classList.add('is-dragging');
        clearTimeout(dragBtn._t);
        dragBtn._t = setTimeout(() => dmgStage.classList.remove('is-dragging'), 1400);
      });
    }

    // Copy buttons
    const copyPrimary = $('#copyPrimaryCmd');
    if (copyPrimary) {
      copyPrimary.addEventListener('click', () => {
        const code = $('#xattrCmd');
        if (code) copyText(code.textContent.trim(), copyPrimary);
      });
    }

    const copySudo = $('#copySudoCmd');
    if (copySudo) {
      copySudo.addEventListener('click', () => copyText(copySudo.dataset.copyText || '', copySudo));
    }

    document.addEventListener('click', () => closeMirroredMenu());
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (state.activeMenuApp) closeMirroredMenu();
        else if (state.settingsOpen) setSettingsOpen(false);
        else if (state.panelOpen) setPanelOpen(false);
      }
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
