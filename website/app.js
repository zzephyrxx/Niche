(() => {
  'use strict';

  const FALLBACK_RELEASE = {
    version: 'v0.1.0',
    dmgUrl: 'https://github.com/zzephyrxx/Niche/releases/download/v0.1.0/Niche-0.1.0-macOS-arm64.dmg',
    sizeText: '2.3 MB',
    sha256: '9195e6786e7b94ac13264d564773659fe7d50bf610481d57aa7843e25383c849'
  };

  const I18N = {
    en: {
      pageTitle: 'Niche — A quiet alcove for your macOS menu bar',
      pageDesc: 'Ultra-lightweight, pure AppKit macOS menu bar alcove utility with native Liquid Glass for macOS 15 Sequoia – macOS 27 Golden Gate.',
      skip: 'Skip to content',
      'nav.overview': 'Overview',
      'nav.compare': 'Compare',
      'nav.features': 'Craft',
      'nav.privacy': 'Privacy',
      'nav.faq': 'FAQ',
      'nav.download': 'Download',
      'hero.title': 'A quiet alcove for your macOS menu bar.',
      'hero.lead': 'Keep a single restrained icon at the top of your screen. Pure AppKit, native Liquid Glass, and ~20 MB resident memory for macOS 15–27.',
      'hero.cta': 'Download for macOS',
      'hero.gatekeeperLink': 'First-launch guide',
      'hero.metaPlatform': 'Apple Silicon · macOS 15–27 · Free & MIT',
      'demo.file': 'File',
      'demo.edit': 'Edit',
      'demo.view': 'View',
      'demo.window': 'Window',
      'demo.alcoveTitle': 'Alcove',
      'demo.alcoveHint': 'Click any icon to mirror its menu',
      'demo.appInput': 'Input',
      'demo.appProxy': 'Proxy',
      'demo.appCapture': 'Capture',
      'demo.appDisplay': 'Display',
      'demo.appClipboard': 'Clipboard',
      'demo.appAudio': 'Audio',
      'demo.reopenHint': 'Click the Niche icon in the menu bar to open the alcove',
      'controls.glass': 'Liquid Glass',
      'controls.glassSystem': 'System',
      'controls.glassClear': 'Clear',
      'controls.glassStandard': 'Standard',
      'controls.glassFrosted': 'Frosted',
      'controls.glyph': 'Menu Bar Glyph',
      'compare.title': 'Clear the notch. Keep the calm.',
      'compare.subtitle': "Background utilities don't need to crowd your camera housing all day. Toggle below to see how Niche reclaims your top bar.",
      'compare.before': 'Before Niche · 12 Icons',
      'compare.after': 'With Niche · 1 Icon',
      'compare.captionBefore': 'Background tools pile up against the MacBook notch, clipping icons and stealing focus every time you glance up.',
      'compare.captionAfter': 'Only one Niche icon stays visible. Every tucked utility remains one click away below the menu bar — no divider arrows, no notch clipping.',
      'features.title': 'Built native from the first line of Swift.',
      'features.subtitle': 'No Electron shell, no simulated cursor hijacking, no visual noise. Just pure AppKit designed around how macOS actually works.',
      'features.f1Title': 'Native zero-simulation hiding',
      'features.f1Body': 'On macOS 27+, Niche updates native per-app menu bar visibility directly — tucked icons disappear cleanly with zero simulated mouse drags and no extra divider glyphs. Automatically falls back to compatibility mode on macOS 15–26.',
      'features.f2Title': 'In-place menu mirroring',
      'features.f2Body': "Left, right, and Control clicks forward straight to tucked items. Standard menus open directly below the alcove icon; ⌥ + Right-click opens Niche's own grouping menu.",
      'features.f3Title': 'First-class input methods',
      'features.f3Body': 'Reads native system and third-party TISInputSource icons directly without custom redraws — click your input source inside the alcove to switch on the spot.',
      'features.f4Title': 'Two-way ⌘+Drag & groups',
      'features.f4Body': 'Hold ⌘ and drag from the top menu bar straight into the alcove to tuck, or drag out to restore. Organize into lightweight groups with atomic JSON persistence.',
      'features.f5Title': 'Pure AppKit · ~20 MB · Built-in auto-updater',
      'features.f5Body': 'Zero third-party UI runtimes. The release DMG weighs ~2.3 MB, Settings frees memory the instant you close it, and a Pure-Foundation GitHub Release updater verifies SHA-256 checksums before atomic self-replacement.',
      'download.title': 'Download Niche',
      'download.subtitle': 'Free, open-source under the MIT License, distributed directly via GitHub Releases.',
      'download.latestTag': 'Latest Release',
      'download.button': 'Download DMG',
      'download.notes': 'Release Notes & All Versions',
      'gk.title': 'Seeing "Niche is damaged / Move to Trash"?',
      'gk.desc': 'Niche is currently distributed as a free open-source build without a paid Apple Developer ID notarization certificate. After dragging <strong>Niche.app</strong> into <strong>Applications</strong>, run this single command in Terminal to clear the macOS download quarantine flag:',
      'gk.copy': 'Copy',
      'gk.copied': 'Copied',
      'gk.fallbackLabel': 'If Terminal asks for elevated permissions (click to copy):',
      'privacy.title': 'Private by architecture.',
      'privacy.subtitle': '100% local-first with zero analytics, zero telemetry, and zero background uploads. The only optional network request is checking GitHub Releases for updates.',
      'privacy.colPerm': 'Permission',
      'privacy.colReq': 'Requirement',
      'privacy.colWhy': 'Why Niche needs it',
      'privacy.required': 'Required',
      'privacy.optional': 'Optional',
      'privacy.p1Name': 'Accessibility',
      'privacy.p1Desc': 'Discovers menu bar items, mirrors standard dropdown menus, and forwards clicks to hidden apps. Never logs keystrokes.',
      'privacy.p2Name': 'Native Hide Access (macOS 27+)',
      'privacy.p2Desc': 'Updates per-app menu bar visibility settings cleanly without simulated mouse drags. Supports single-file authorization.',
      'privacy.p3Name': 'Screen Recording',
      'privacy.p3Desc': 'Samples backdrop luminance behind Clear Glass to keep labels legible. Processed strictly in memory — never saved or uploaded.',
      'faq.title': 'Frequently asked questions',
      'faq.q1': 'Why does macOS say "Niche is damaged and can\'t be opened"?',
      'faq.a1': 'Apple\'s Gatekeeper quarantines apps downloaded from the web unless signed with a paid Apple Developer ID certificate. Niche is completely open-source and ad-hoc signed, so running <code>xattr -cr /Applications/Niche.app</code> once removes the quarantine attribute safely.',
      'faq.q2': 'What is the difference between macOS 15–26 and macOS 27+?',
      'faq.a2': 'On macOS 27 Golden Gate and newer, Niche integrates with native per-app menu bar visibility settings to hide apps silently without extra dividers. On macOS 15 Sequoia and macOS 26, Niche automatically falls back to compatibility mode while preserving the full Liquid Glass alcove experience.',
      'faq.q3': 'Clicks stopped responding after updating — how do I fix it?',
      'faq.a3': 'Because ad-hoc signed builds change code signature hashes between versions, macOS may pause Accessibility permission after an update. Open <strong>Niche Settings → Permissions</strong> and re-toggle Accessibility for the updated binary.',
      'faq.q4': 'Does Niche work on Intel Macs?',
      'faq.a4': 'The pre-built v0.1.0 DMG targets Apple Silicon (<code>arm64</code>). Intel (<code>x86_64</code>) users on macOS 15+ can compile directly from source in seconds with Swift 6 via <code>./Scripts/build-dmg.sh</code>. Universal binaries are on the roadmap.',
      'faq.q5': 'How does the built-in auto-updater work?',
      'faq.a5': 'Niche includes a lightweight Pure-Foundation updater that checks GitHub Releases, verifies the downloaded DMG against its published SHA-256 checksum, swaps the bundle atomically, and rolls back automatically if anything fails. You can disable automatic checks anytime in Settings → About.',
      'footer.license': 'MIT License',
      'footer.releases': 'Releases',
      'footer.bug': 'Report a Bug',
      'footer.feature': 'Feature Request'
    },
    zh: {
      pageTitle: 'Niche — 给菜单栏应用，一方安静克制的壁龛',
      pageDesc: '极致轻量、纯原生 AppKit 打造的 macOS 菜单栏收纳与液态玻璃隐藏工具（支持 macOS 15 Sequoia – macOS 27 Golden Gate）。',
      skip: '跳至正文',
      'nav.overview': '交互预览',
      'nav.compare': '效果对比',
      'nav.features': '核心特性',
      'nav.privacy': '隐私与权限',
      'nav.faq': '常见问题',
      'nav.download': '下载',
      'hero.title': '给常驻后台的菜单栏应用，<br>一方安静克制的壁龛。',
      'hero.lead': '顶部菜单栏仅留唯一 Niche 图标。纯原生 AppKit、系统级液态玻璃、日常常驻约 20 MB 内存，支持 macOS 15–27。',
      'hero.cta': '下载 macOS 版',
      'hero.gatekeeperLink': '首次打开指引',
      'hero.metaPlatform': 'Apple Silicon · macOS 15–27 · 免费开源 MIT',
      'demo.file': '文件',
      'demo.edit': '编辑',
      'demo.view': '显示',
      'demo.window': '窗口',
      'demo.alcoveTitle': '壁龛',
      'demo.alcoveHint': '点击任意图标体验就地菜单镜像',
      'demo.appInput': '输入法',
      'demo.appProxy': '代理',
      'demo.appCapture': '截图',
      'demo.appDisplay': '亮度',
      'demo.appClipboard': '剪贴板',
      'demo.appAudio': '音频',
      'demo.reopenHint': '点击顶部菜单栏中的 Niche 图标重新展开壁龛',
      'controls.glass': '液态玻璃材质',
      'controls.glassSystem': '跟随系统',
      'controls.glassClear': '清透',
      'controls.glassStandard': '标准',
      'controls.glassFrosted': '柔雾',
      'controls.glyph': '顶栏图标样式',
      'compare.title': '把刘海还给留白，把安静还给桌面。',
      'compare.subtitle': '常驻后台的小工具无需整天挤占顶部菜单栏。切换下方视图，直观感受收纳前后的区别。',
      'compare.before': '收纳前 · 12 个图标',
      'compare.after': '使用 Niche · 仅 1 个图标',
      'compare.captionBefore': '后台工具不断向右堆积并撞上 MacBook 刘海，图标被裁切，每次抬头都被零碎视觉打扰。',
      'compare.captionAfter': '顶部仅保留唯一一个 Niche 图标。所有被收纳的应用都安静藏在下方壁龛中，无多余分隔箭头、彻底告别刘海裁切。',
      'features.title': '从第一行 Swift 起，纯粹原生。',
      'features.subtitle': '无 Electron 外壳、无模拟鼠标劫持、无冗余视觉噪声。围绕 macOS 原生机制克制打磨。',
      'features.f1Title': '零鼠标模拟原生隐藏',
      'features.f1Body': '在 macOS 27+ 上直接接入原生按应用菜单栏可见性配置，收纳即由系统无感隐藏，零鼠标模拟、无需额外 » 分隔符；macOS 15–26 自动回退兼容模式。',
      'features.f2Title': '图标下方就地菜单镜像',
      'features.f2Body': '左键、右键与 Control 点按直接转发给原菜单栏图标，标准菜单在图标下方就地展开；⌥ + 右键打开 Niche 专属分组管理菜单。',
      'features.f3Title': '原生输入法一等支持',
      'features.f3Body': '直接读取系统与第三方输入法的 TISInputSource 原生图标（零自绘），在壁龛内一点即可就地切换中英文输入源。',
      'features.f4Title': '直觉化 ⌘ 双向拖拽与分组',
      'features.f4Body': '按住 ⌘ 从顶栏直接拖入壁龛隐藏，拖出即可放回顶栏。支持自由排序、轻量自定义分组与原子化 JSON 持久化。',
      'features.f5Title': '纯 AppKit · 约 20 MB · 内置自动更新',
      'features.f5Body': '零第三方 UI 框架负担，DMG 安装包仅约 2.3 MB，关闭设置窗即刻释放内存；内置纯 Foundation 自动更新器，支持 SHA-256 校验与原子替换回滚。',
      'download.title': '下载 Niche',
      'download.subtitle': '基于 MIT 协议免费开源，安装包通过 GitHub Releases 直接分发。',
      'download.latestTag': '最新版本',
      'download.button': '下载 DMG 安装包',
      'download.notes': '查看更新日志与全部版本',
      'gk.title': '首次打开提示「已损坏，应移到废纸篓」？',
      'gk.desc': '由于本项目为免费开源分发，暂未购买付费 Apple Developer ID 公证证书，macOS 会为浏览器下载的镜像添加隔离属性。将 <strong>Niche.app</strong> 拖入 <strong>应用程序（Applications）</strong> 后，在终端执行以下一行命令即可正常打开：',
      'gk.copy': '一键复制',
      'gk.copied': '已复制',
      'gk.fallbackLabel': '如终端提示权限不足，可点击复制管理员命令：',
      'privacy.title': '从架构起，本地优先。',
      'privacy.subtitle': '100% 本地运行，无任何统计、埋点或数据上传。应用唯一可能发起的网络请求仅用于检查 GitHub Releases 更新，可随时关闭。',
      'privacy.colPerm': '系统权限',
      'privacy.colReq': '是否必需',
      'privacy.colWhy': '用途说明',
      'privacy.required': '必需',
      'privacy.optional': '可选',
      'privacy.p1Name': '辅助功能（Accessibility）',
      'privacy.p1Desc': '用于发现菜单栏状态项、镜像标准下拉菜单并转发点击操作，绝不记录任何键盘输入。',
      'privacy.p2Name': '原生隐藏权限（macOS 27+）',
      'privacy.p2Desc': '读写按应用菜单栏可见性配置，实现零鼠标模拟的无感隐藏，支持单文件授权。',
      'privacy.p3Name': '屏幕录制（Screen Recording）',
      'privacy.p3Desc': '仅用于实时采样清透玻璃背后的画面亮度以自适应文字对比度，画面仅在内存中处理，绝不保存或上传。',
      'faq.title': '常见问题',
      'faq.q1': '为什么 macOS 会提示「Niche 已损坏，无法打开，应移到废纸篓」？',
      'faq.a1': 'macOS Gatekeeper 会对未经过付费 Apple Developer ID 公证的网络下载应用标记隔离属性。Niche 为开源免费项目并采用本地临时签名，在终端执行一次 <code>xattr -cr /Applications/Niche.app</code> 即可安全解除隔离。',
      'faq.q2': 'macOS 15–26 和 macOS 27+ 的体验有什么区别？',
      'faq.a2': '在 macOS 27 Golden Gate 及更高版本上，Niche 直接调用系统原生按应用隐藏配置，无需额外分隔图标；在 macOS 15 Sequoia 与 macOS 26 上会自动启用兼容模式，同样享有完整的液态玻璃壁龛体验。',
      'faq.q3': '更新版本后点击壁龛里的图标没有响应怎么办？',
      'faq.a3': '由于临时签名构建在更新后代码哈希会发生变化，系统可能会暂停旧版本的辅助功能授权。打开 <strong>Niche 设置 → 权限</strong> 重新勾选一次「辅助功能」即可恢复。',
      'faq.q4': '支持 Intel 芯片的 Mac 吗？',
      'faq.a4': '当前预编译的 v0.1.0 安装包面向 Apple Silicon（<code>arm64</code>）。Intel（<code>x86_64</code>）用户在 macOS 15+ 上可使用 Swift 6 运行 <code>./Scripts/build-dmg.sh</code> 直接从源码秒级构建；Universal 通用安装包已在路线图中。',
      'faq.q5': '内置自动更新是如何工作的？',
      'faq.a5': 'Niche 内置纯 Foundation 编写的轻量更新器，自动检查 GitHub Releases、校验下载包的 SHA-256 摘要，并执行原子替换重启（异常时自动回滚）。你也可以在「设置 → 关于」中随时关闭自动检查。',
      'footer.license': 'MIT 开源协议',
      'footer.releases': '版本发布',
      'footer.bug': '反馈问题',
      'footer.feature': '功能建议'
    }
  };

  // Interactive mirrored menus per demo app
  const DEMO_MENUS = {
    input: {
      stateKey: 'inputMode',
      options: [
        { id: 'pinyin', badge: '拼', en: 'Pinyin — Simplified', zh: '简体拼音' },
        { id: 'abc', badge: 'A', en: 'ABC', zh: 'ABC 英文' },
        { id: 'jp', badge: 'あ', en: 'Hiragana', zh: '日文平假名' }
      ]
    },
    proxy: {
      stateKey: 'proxyMode',
      options: [
        { id: 'rule', en: 'Rule Mode', zh: '规则分流模式' },
        { id: 'global', en: 'Global Proxy', zh: '全局代理模式' },
        { id: 'direct', en: 'Direct Connection', zh: '直连模式' }
      ]
    },
    capture: {
      stateKey: 'captureMode',
      options: [
        { id: 'area', en: 'Capture Area  ⇧⌘4', zh: '区域截图  ⇧⌘4' },
        { id: 'scroll', en: 'Scrolling Capture', zh: '滚动长截图' },
        { id: 'pin', en: 'Pin to Screen', zh: '贴图到桌面' }
      ]
    },
    display: {
      stateKey: 'displayMode',
      options: [
        { id: '100', en: 'Studio Display · 100%', zh: '外接显示器 · 100%' },
        { id: '75', en: 'Studio Display · 75%', zh: '外接显示器 · 75%' },
        { id: '50', en: 'Studio Display · 50%', zh: '外接显示器 · 50%' }
      ]
    },
    clipboard: {
      stateKey: 'clipMode',
      options: [
        { id: 'cmd', en: 'xattr -cr /Applications/Niche.app', zh: 'xattr -cr /Applications/Niche.app' },
        { id: 'url', en: 'github.com/zzephyrxx/Niche', zh: 'github.com/zzephyrxx/Niche' },
        { id: 'clear', en: 'Clear History', zh: '清空剪贴板历史' }
      ]
    },
    audio: {
      stateKey: 'audioMode',
      options: [
        { id: 'airpods', en: 'AirPods Pro', zh: 'AirPods Pro' },
        { id: 'speakers', en: 'MacBook Pro Speakers', zh: 'MacBook Pro 扬声器' },
        { id: 'studio', en: 'Studio Display Audio', zh: 'Studio Display 音频' }
      ]
    }
  };

  const state = {
    lang: document.documentElement.getAttribute('lang') === 'zh-CN' ? 'zh' : 'en',
    theme: document.documentElement.getAttribute('data-theme') || 'light',
    alcoveOpen: true,
    activeMenuApp: null,
    compare: 'after',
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
      if (key === 'hero.title' || key.startsWith('gk.desc') || key.startsWith('faq.a')) {
        el.innerHTML = val;
      } else {
        el.textContent = val;
      }
    });

    $$('.lang-btn').forEach((btn) => {
      btn.setAttribute('aria-pressed', String(btn.dataset.langChoice === state.lang));
    });

    updateCompareCaption();
    updateClock();
    alignAlcoveArrow();
    if (state.activeMenuApp) {
      renderMirroredMenu(state.activeMenuApp);
    }

    try {
      localStorage.setItem('niche-lang', state.lang);
    } catch (e) {}
  }

  function applyTheme(theme) {
    state.theme = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', state.theme);
    try {
      localStorage.setItem('niche-theme', state.theme);
    } catch (e) {}
  }

  function alignAlcoveArrow() {
    const trigger = $('#nicheTrigger');
    const panel = $('#alcovePanel');
    if (!trigger || !panel) return;
    const triggerRect = trigger.getBoundingClientRect();
    const panelRect = panel.getBoundingClientRect();
    if (panelRect.width <= 0) return;
    const centerX = triggerRect.left + triggerRect.width / 2 - panelRect.left;
    const clamped = Math.max(24, Math.min(panelRect.width - 24, centerX));
    panel.style.setProperty('--arrow-left', `${clamped.toFixed(1)}px`);
  }

  function updateClock() {
    const clock = $('#menubarClock');
    if (!clock) return;
    const now = new Date();
    const hours = String(now.getHours()).padStart(2, '0');
    const mins = String(now.getMinutes()).padStart(2, '0');
    const daysEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const daysZh = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const day = state.lang === 'zh' ? daysZh[now.getDay()] : daysEn[now.getDay()];
    clock.textContent = `${day} ${hours}:${mins}`;
    requestAnimationFrame(alignAlcoveArrow);
  }

  // Interactive Hero Alcove & Mirrored Menus
  function setAlcoveOpen(open) {
    state.alcoveOpen = open;
    const panel = $('#alcovePanel');
    const trigger = $('#nicheTrigger');
    const hint = $('#stageClosedHint');
    if (!panel || !trigger) return;

    panel.classList.toggle('is-open', open);
    trigger.classList.toggle('is-active', open);
    trigger.setAttribute('aria-expanded', String(open));
    if (hint) hint.hidden = open;

    if (!open) {
      closeMirroredMenu();
    }
  }

  function closeMirroredMenu() {
    state.activeMenuApp = null;
    const menu = $('#mirroredMenu');
    if (menu) {
      menu.hidden = true;
      menu.innerHTML = '';
    }
    $$('.alcove-tile').forEach((btn) => btn.classList.remove('is-selected'));
  }

  function renderMirroredMenu(appId) {
    const spec = DEMO_MENUS[appId];
    const menu = $('#mirroredMenu');
    const tile = $(`.alcove-tile[data-app="${appId}"]`);
    const panel = $('#alcovePanel');
    if (!spec || !menu || !tile || !panel) return;

    state.activeMenuApp = appId;
    $$('.alcove-tile').forEach((btn) => btn.classList.toggle('is-selected', btn === tile));

    const currentVal = state.demoValues[spec.stateKey];
    menu.innerHTML = '';

    spec.options.forEach((opt) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'mirror-item';
      btn.setAttribute('role', 'menuitem');

      const label = document.createElement('span');
      label.textContent = state.lang === 'zh' ? opt.zh : opt.en;

      const check = document.createElement('span');
      check.className = 'mirror-check';
      check.textContent = opt.id === currentVal ? '✓' : '';

      btn.append(label, check);
      btn.addEventListener('click', (e) => {
        e.stopPropagation();
        state.demoValues[spec.stateKey] = opt.id;
        if (appId === 'input' && opt.badge) {
          const badge = $('#inputIconBadge');
          if (badge) badge.textContent = opt.badge;
        }
        const statusEl = $('#alcoveStatusText');
        if (statusEl) {
          statusEl.textContent = state.lang === 'zh' ? `已切换：${opt.zh}` : `Switched: ${opt.en}`;
        }
        closeMirroredMenu();
      });
      menu.appendChild(btn);
    });

    // Align mirrored dropdown neatly beneath clicked icon
    const tileRect = tile.getBoundingClientRect();
    const panelRect = panel.getBoundingClientRect();
    const leftOffset = Math.max(8, Math.min(panelRect.width - 208, tileRect.left - panelRect.left - 12));
    menu.style.left = `${leftOffset}px`;
    menu.hidden = false;
  }

  function updateCompareCaption() {
    const caption = $('#compareCaption');
    if (!caption) return;
    const key = state.compare === 'before' ? 'compare.captionBefore' : 'compare.captionAfter';
    caption.setAttribute('data-i18n', key);
    caption.textContent = t(key);
  }

  // Copy to clipboard helper with accessible confirmation
  async function copyText(text, triggerBtn) {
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

      if (triggerBtn && triggerBtn.classList.contains('copy-btn')) {
        const span = triggerBtn.querySelector('span');
        triggerBtn.classList.add('is-copied');
        if (span) span.textContent = t('gk.copied');
        clearTimeout(triggerBtn._copyTimer);
        triggerBtn._copyTimer = setTimeout(() => {
          triggerBtn.classList.remove('is-copied');
          if (span) span.textContent = t('gk.copy');
        }, 1800);
      } else if (triggerBtn) {
        const originalBorder = triggerBtn.style.borderColor;
        triggerBtn.style.borderColor = 'var(--accent)';
        clearTimeout(triggerBtn._copyTimer);
        triggerBtn._copyTimer = setTimeout(() => {
          triggerBtn.style.borderColor = originalBorder;
        }, 1200);
      }
    } catch (e) {}
  }

  // Live GitHub Latest Release Hydration (cached in sessionStorage for 10 min)
  function applyReleaseData(data) {
    if (!data) return;
    $$('.release-version-text').forEach((el) => { el.textContent = data.version; });
    $$('.release-size-text').forEach((el) => { el.textContent = data.sizeText; });

    const heroBtn = $('#heroDownloadBtn');
    const cardBtn = $('#cardDownloadBtn');
    if (heroBtn && data.dmgUrl) heroBtn.href = data.dmgUrl;
    if (cardBtn && data.dmgUrl) cardBtn.href = data.dmgUrl;

    const shaEl = $('#releaseSha');
    if (shaEl && data.sha256) shaEl.textContent = data.sha256;
  }

  async function hydrateLatestRelease() {
    applyReleaseData(FALLBACK_RELEASE);

    const CACHE_KEY = 'niche-latest-release-v1';
    try {
      const cachedRaw = sessionStorage.getItem(CACHE_KEY);
      if (cachedRaw) {
        const cached = JSON.parse(cachedRaw);
        if (Date.now() - cached.ts < 10 * 60 * 1000 && cached.data) {
          applyReleaseData(cached.data);
          return;
        }
      }
    } catch (e) {}

    try {
      const resp = await fetch('https://api.github.com/repos/zzephyrxx/Niche/releases/latest', {
        headers: { Accept: 'application/vnd.github+json' }
      });
      if (!resp.ok) return;
      const json = await resp.json();
      const assets = Array.isArray(json.assets) ? json.assets : [];
      const dmg = assets.find((a) => /\.dmg$/i.test(a.name || '')) || assets[0];
      if (!dmg) return;

      const sizeMB = dmg.size ? `${(dmg.size / (1024 * 1024)).toFixed(1)} MB` : FALLBACK_RELEASE.sizeText;
      let sha = FALLBACK_RELEASE.sha256;
      if (typeof dmg.digest === 'string' && dmg.digest.startsWith('sha256:')) {
        sha = dmg.digest.slice(7);
      }

      const data = {
        version: json.tag_name || FALLBACK_RELEASE.version,
        dmgUrl: dmg.browser_download_url || FALLBACK_RELEASE.dmgUrl,
        sizeText: sizeMB,
        sha256: sha
      };

      applyReleaseData(data);
      try {
        sessionStorage.setItem(CACHE_KEY, JSON.stringify({ ts: Date.now(), data }));
      } catch (e) {}
    } catch (e) {
      // Keep verified static fallback silently
    }
  }

  // Event Wiring
  function init() {
    applyLanguage(state.lang);
    applyTheme(state.theme);
    updateClock();
    alignAlcoveArrow();
    window.addEventListener('resize', alignAlcoveArrow);
    setInterval(updateClock, 30000);
    hydrateLatestRelease();

    // Language switcher
    $$('.lang-btn').forEach((btn) => {
      btn.addEventListener('click', () => applyLanguage(btn.dataset.langChoice));
    });

    // Theme toggle
    const themeToggle = $('#themeToggle');
    if (themeToggle) {
      themeToggle.addEventListener('click', () => {
        applyTheme(state.theme === 'dark' ? 'light' : 'dark');
      });
    }

    // Niche menu bar icon toggle
    const nicheTrigger = $('#nicheTrigger');
    if (nicheTrigger) {
      nicheTrigger.addEventListener('click', (e) => {
        e.stopPropagation();
        setAlcoveOpen(!state.alcoveOpen);
      });
    }

    const reopenBtn = $('#reopenAlcoveBtn');
    if (reopenBtn) {
      reopenBtn.addEventListener('click', () => setAlcoveOpen(true));
    }

    // Alcove icon clicks -> mirrored menu
    $$('.alcove-tile').forEach((tile) => {
      tile.addEventListener('click', (e) => {
        e.stopPropagation();
        const appId = tile.dataset.app;
        if (state.activeMenuApp === appId) {
          closeMirroredMenu();
        } else {
          renderMirroredMenu(appId);
        }
      });
    });

    // Dismiss mirrored menu on outside click or Escape
    document.addEventListener('click', () => closeMirroredMenu());
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (state.activeMenuApp) {
          closeMirroredMenu();
        } else if (state.alcoveOpen) {
          setAlcoveOpen(false);
        }
      }
    });

    // Liquid Glass material selector
    $$('[data-glass-choice]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const preset = btn.dataset.glassChoice;
        const stage = $('#macStage');
        if (stage) stage.setAttribute('data-glass', preset);
        $$('[data-glass-choice]').forEach((b) => {
          const active = b === btn;
          b.classList.toggle('is-active', active);
          b.setAttribute('aria-pressed', String(active));
        });
        if (!state.alcoveOpen) setAlcoveOpen(true);
      });
    });

    // 9 Authentic Niche SVG Glyph selector
    $$('.glyph-btn').forEach((btn) => {
      btn.addEventListener('click', () => {
        const file = btn.dataset.glyph;
        const menubarGlyph = $('#menubarGlyph');
        if (menubarGlyph) {
          menubarGlyph.style.setProperty('--glyph-url', `url('assets/icons/${file}')`);
        }
        $$('.glyph-btn').forEach((b) => {
          const active = b === btn;
          b.classList.toggle('is-active', active);
          b.setAttribute('aria-pressed', String(active));
        });
      });
    });

    // Before / After comparison switcher
    $$('[data-compare-choice]').forEach((btn) => {
      btn.addEventListener('click', () => {
        state.compare = btn.dataset.compareChoice;
        const card = $('#compareCard');
        if (card) card.setAttribute('data-state', state.compare);
        $$('[data-compare-choice]').forEach((b) => {
          const active = b === btn;
          b.classList.toggle('is-active', active);
          b.setAttribute('aria-selected', String(active));
        });
        updateCompareCaption();
      });
    });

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
      copySudo.addEventListener('click', () => {
        copyText(copySudo.dataset.copyText || '', copySudo);
      });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
