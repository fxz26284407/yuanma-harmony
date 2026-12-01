import { ChecklistStep, TaskChecklist } from '../model/UiTypes';
import { GatewayGuide } from './GatewayGuide';
import { RuntimeControls } from './RuntimeControls';
import { MarkdownBody } from './MarkdownBody';
import { AgentSwitcher } from './AgentSwitcher';
import { ChangesCard } from './ChangesCard';
import { DiffViewer } from './DiffViewer';
import { ExecutionLabel } from './ExecutionLabel';
import { SheetHeader } from './SheetHeader';
import { PermissionPanel } from './PermissionPanel';
import { QueuedMessageCard } from './QueuedMessageCard';
import { MentionControls } from './MentionControls';
import { ExtensionIcon } from './ExtensionIcon';
import { ImageViewer } from './ImageViewer';
import { display, KeyboardAvoidMode } from '@kit.ArkUI';
import { RequestPanel } from './RequestPanel';
import { SettingsPanel } from './SettingsPanel';
import { AppTheme } from '../theme/AppTheme';
import { ModelControls } from './ModelControls';
import { TranscriptView } from './TranscriptView';
import { NavigationDrawer } from './NavigationDrawer';
import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { UiState, ThreadAction, ThreadManagementRequest, ProjectItem, ThreadItem, NavigationThread, NavigationSection, MessageView, ApprovalItem, SnapshotMessage, ImageReference, ExtensionItem, DraftImage } from '../model/UiState';

@Component
export struct WorkspaceView {
  @ObjectLink client: UiState;
  @State private page: string = 'connect';
  private gatewayGuideReturn: string = 'connect';
  @State private quickContextId: string = '';
  @State private renameThread: NavigationThread | undefined = undefined;
  @State private renameText: string = '';
  @State private showThreadRename: boolean = false;
  @State private showPermissions: boolean = false;
  @State private showProjects: boolean = false;
  @State private workTab: number = 0;
  @State private material: string = '';
  @State private showComputerSwitch: boolean = false;
  private pendingPairMaterial: string = '';
  @State private showPairMaterial: boolean = false;
  @State private showConnectionInfo: boolean = false;
  @State private errorText: string = '';
  @State private syncErrorText: string = '';
  @State private showRequest: boolean = false;
  @State private activeRequestId: string = '';
  @State private scanning: boolean = false;
  @State private submitting: boolean = false;
  @State private threadSearch: string = '';
  @State private sidebarOpen: boolean = false;
  @State private wideScreen: boolean = false;
  @State private showAttachmentChoices: boolean = false;
  @State private composerMenuVersion: number = 0;
  @State private viewportWidth: number = 390;
  private viewportHeight: number = 0;
  private sidebarChoice: boolean | undefined = undefined;
  @State private foldStatus: display.FoldStatus = display.FoldStatus.FOLD_STATUS_UNKNOWN;
  @State private foldBlur: number = 0;
  @State private foldOpening: boolean = true;
  private foldTimer: number = -1;
  private foldListening: boolean = false;
  private foldModeListening: boolean = false;
  private foldChanged = (status: display.FoldStatus): void => {
    if (status === this.foldStatus) { return; }
    const previous: display.FoldStatus = this.foldStatus;
    this.foldStatus = status;
    this.foldOpening = status === display.FoldStatus.FOLD_STATUS_EXPANDED || previous === display.FoldStatus.FOLD_STATUS_FOLDED;
    this.updateSidebarLayout();
    clearTimeout(this.foldTimer);
    this.getUIContext().animateTo({ duration: this.client.reduceMotion ? 0 : 160, curve: Curve.EaseOut }, () => { this.foldBlur = this.client.reduceMotion ? 0 : 18; });
    this.foldTimer = setTimeout(() => { this.finishFoldTransition(); }, 220);
  };
  private foldModeChanged = (_mode: display.FoldDisplayMode): void => {
    clearTimeout(this.foldTimer);
    this.foldBlur = this.client.reduceMotion ? 0 : 18;
    this.foldTimer = setTimeout(() => { this.finishFoldTransition(); }, 16);
  };
  private finishFoldTransition(): void {
    clearTimeout(this.foldTimer);
    this.getUIContext().animateTo({ duration: this.client.reduceMotion ? 0 : 300, curve: Curve.EaseOut }, () => { this.foldBlur = 0; });
  }
  private updateSidebarLayout(): void {
    const embedded: boolean = this.viewportWidth >= 840 || (this.viewportWidth >= 600 && (this.viewportWidth > this.viewportHeight || this.foldStatus === display.FoldStatus.FOLD_STATUS_EXPANDED));
    if (embedded !== this.wideScreen) { this.wideScreen = embedded; this.sidebarOpen = this.sidebarChoice ?? embedded; }
  }
  private chatScroll: Scroller = new Scroller();
  private contentHeight: number = 0;
  private chatHeight: number = 0;
  @State private followLatest: boolean = true;
  private scrollLatest(): void { if (this.page !== 'chat' || this.chatHeight <= 0 || this.contentHeight <= 0) { return; } this.chatScroll.scrollTo({ xOffset: 0, yOffset: Math.max(0, this.contentHeight - this.chatHeight), animation: false }); }
  private refreshTimer: number = -1;
  private refreshedAt: number = 0;
  private connectionVersion: number = -1;
  private hasActiveExecution(): boolean { return this.client.messages.some((m: MessageView) => m.turnId === this.client.currentTurnId && m.role === 'tool' && !!m.execution && ['running', 'waiting', 'pending'].includes(m.status) && (m.execution.kind !== 'reasoning' || this.client.showReasoning)); }

  aboutToAppear(): void {
    try {
      if (display.isFoldable()) {
        this.foldStatus = display.getFoldStatus();
        display.on('foldStatusChange', this.foldChanged); this.foldListening = true;
        display.on('foldDisplayModeChange', this.foldModeChanged); this.foldModeListening = true;
      }
    } catch (_) { console.warn('折叠监听不可用，使用窗口尺寸布局'); }
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.client.initialize(context).then(async () => { if (this.client.reconnectEnabled && this.client.hasKnownMac && !this.client.authenticated && !this.client.busy) { await this.client.reconnect(); } if (this.client.authenticated) { await this.client.refreshNavigation(); if (!this.scanning && !this.showComputerSwitch && !this.showPairMaterial) { this.page = 'chat'; if (!this.client.selectedProjectId) { this.showProjects = true; } } } }).catch((error: Error) => { this.errorText = this.safeError(error); });
    this.refreshTimer = setInterval(() => {
      if (this.client.authenticated && this.client.connectionVersion !== this.connectionVersion) { this.connectionVersion = this.client.connectionVersion; this.errorText = ''; this.syncErrorText = ''; if (this.page === 'connect' && !this.scanning && !this.showComputerSwitch && !this.showPairMaterial) { this.page = 'chat'; this.showProjects = !this.client.selectedProjectId; } }
      const cadence: number = this.client.selectedAgent === 'antigravity' && this.client.currentTurnId && !this.client.waiting ? 300 : 2000;
      if (this.page === 'chat' && this.client.authenticated && !this.client.busy && Date.now() - this.refreshedAt >= cadence) { this.refreshedAt = Date.now(); this.client.refresh().then(() => { this.syncErrorText = ''; }).catch((error: Error) => { this.syncErrorText = this.safeError(error); }); }
    }, 300);
  }
  aboutToDisappear(): void {
    clearInterval(this.refreshTimer); clearTimeout(this.foldTimer);
    if (this.foldListening) { try { display.off('foldStatusChange', this.foldChanged); } catch (_) {} this.foldListening = false; }
    if (this.foldModeListening) { try { display.off('foldDisplayModeChange', this.foldModeChanged); } catch (_) {} this.foldModeListening = false; }
  }
  private safeError(error: Error): string {
    if (!this.client.userFacingError(error)) { return ''; }
    if (error.message.includes('UNSAFE_THREAD')) { return '该会话权限过宽，电脑网关当前拒绝控制。请选择受限会话。'; }
    if (error.message.includes('AUTH_')) { return '设备鉴权已失效，请重新连接或在电脑检查授权。'; }
    return error.message.slice(0, 220);
  }
  private setSidebar(show: boolean): void { this.getUIContext().animateTo({ duration: this.client.reduceMotion ? 0 : 220, curve: Curve.EaseOut }, () => { this.sidebarOpen = show; }); }
  private resizeWorkspace(area: Area): void {
    const width: number = Number(area.width);
    const height: number = Number(area.height);
    this.viewportWidth = width; this.viewportHeight = height;
    this.updateSidebarLayout();
  }
  private navigateFromSidebar(page: string): void { if (!this.wideScreen) { this.setSidebar(false); } this.changePage(page); }
  private changePage(page: string): void {
    if (page !== 'connect') { this.showComputerSwitch = false; this.pendingPairMaterial = ''; }
    if (page === 'gateway-guide' || page === 'gateway-update') { this.gatewayGuideReturn = this.page; }
    if (page === 'new-conversation') { this.workTab = 0; this.showProjects = true; return; }
    this.getUIContext().animateTo({ duration: this.client.reduceMotion ? 0 : 160, curve: Curve.EaseOut }, () => { this.page = page; });
  }
  private openChanges(turnId: string): void { this.client.openChanges(turnId).then(() => { this.changePage('diff'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); }
  private async pair(switchComputer: boolean = false): Promise<void> {
    this.errorText = ''; const value: string = switchComputer ? this.pendingPairMaterial : this.material;
    this.material = ''; this.pendingPairMaterial = ''; this.showComputerSwitch = false;
    try { await this.client.pair(value, switchComputer); this.changePage('chat'); this.showProjects = !this.client.selectedProjectId; }
    catch (error) {
      const failed = error as Error;
      if (failed.name === 'ComputerChangeRequiredError') { this.pendingPairMaterial = value; this.showComputerSwitch = true; }
      else { this.errorText = this.safeError(failed); }
    }
  }
  private async scan(): Promise<void> {
    if (this.scanning || (this.client.busy && !this.client.recovering)) { return; } this.scanning = true; this.errorText = '';
    this.pendingPairMaterial = ''; this.showComputerSwitch = false;
    const resumeConnection: boolean = this.client.reconnectEnabled;
    if (this.client.hasKnownMac) { this.client.pauseConnection(); }
    try {
      const result = await scanBarcode.startScanForResult(this.getUIContext().getHostContext() as common.UIAbilityContext,
        { scanTypes: [scanCore.ScanType.QR_CODE], enableMultiMode: false, enableAlbum: true });
      this.material = result.originalValue; await this.pair();
    } catch (_) { this.errorText = '扫码未完成，可重新扫码或使用配对材料。'; }
    finally { this.scanning = false; if (resumeConnection && this.client.hasKnownMac && !this.client.authenticated) { this.client.reconnect().catch((error: Error) => { this.errorText = this.safeError(error); }); } }
  }

  private async createInWorkspace(section: NavigationSection): Promise<void> {
    this.errorText = '';
    try { await this.client.createThread(section); this.showProjects = false; this.changePage('chat'); }
    catch (error) { this.errorText = this.safeError(error as Error); }
  }

  private async openProject(project: ProjectItem): Promise<void> {
    this.errorText = '';
    try {
      await this.client.selectProject(project.id);
      if (project.capability === 'control' && this.client.canCreateThread) { await this.client.createThread(); this.changePage('chat'); }
      else { this.changePage('threads'); }
      this.showProjects = false;
    } catch (error) { this.errorText = this.safeError(error as Error); }
  }

  private showsBackButton(): boolean { return ['settings', 'connect', 'message', 'image', 'diff', 'gateway-guide', 'gateway-update'].includes(this.page); }

  @Builder
  private Header() {
    Row({ space: 10 }) {
      Button() {
        if (this.showsBackButton()) { SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(21).fontColor([AppTheme.text]) }
        else { Image(this.sidebarOpen ? $r('app.media.navigation_sidebar') : $r('app.media.navigation_sidebar_closed')).width(24).height(24).objectFit(ImageFit.Contain).colorFilter(AppTheme.secondary) }
      }
        .id(this.showsBackButton() ? 'back-button' : 'navigation-toggle').width(44).height(44).backgroundColor(Color.Transparent).accessibilityText(this.showsBackButton() ? (this.page === 'gateway-guide' ? '返回上一页' : '返回会话') : this.sidebarOpen ? '收起侧栏' : '展开侧栏')
        .onClick(() => { if (this.showsBackButton()) { this.changePage((this.page === 'gateway-guide' || this.page === 'gateway-update') ? this.gatewayGuideReturn : 'chat'); } else { this.sidebarChoice = !this.sidebarOpen; this.setSidebar(this.sidebarChoice); if (this.sidebarOpen) { this.client.refreshNavigation().catch((e: Error) => { this.errorText = this.safeError(e); }); } } })
      Column({ space: 3 }) {
        Row({ space: 6 }) { Text(this.page === 'gateway-update' ? '更新电脑网关' : this.page === 'gateway-guide' ? '网关搭建说明' : this.page === 'settings' ? '设置' : this.page === 'connect' ? '连接电脑' : this.page === 'diff' ? '代码变更' : this.page === 'image' ? (this.client.imageLabel || '图片') : this.page === 'message' ? '完整内容' : this.page === 'chat' ? (this.client.activeContainerName || (this.client.canCreateThread ? '新任务' : '选择会话')) : '远码').fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }); if (this.page === 'chat' && this.client.authenticated) { SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(10).fontColor([AppTheme.secondary]) } }

        if (this.page === 'chat' || this.page === 'projects' || this.page === 'threads') { Text(this.client.selectedThreadName || (this.client.authenticated ? '已连接电脑' : this.client.status)).fontSize(11).fontColor(AppTheme.secondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }) }
      }.layoutWeight(1).alignItems(HorizontalAlign.Center).constraintSize({ minHeight: 44 }).id('project-selector').accessibilityText('选择' + this.client.containerName + '或最近会话').onClick(() => { if (this.page === 'chat' && this.client.authenticated) { this.showProjects = true; this.client.refreshNavigation().catch((e: Error) => { this.errorText = this.safeError(e); }); } })
      AgentSwitcher({ client: this.client,
        onChanging: () => { this.sidebarOpen = false; this.threadSearch = ''; this.workTab = 0; this.activeRequestId = ''; this.quickContextId = ''; this.showThreadRename = false; this.renameThread = undefined; this.showConnectionInfo = false; this.showProjects = false; this.showPermissions = false; this.showRequest = false; this.material = ''; this.pendingPairMaterial = ''; this.showComputerSwitch = false; this.showPairMaterial = false; this.errorText = ''; this.syncErrorText = ''; this.changePage('connect'); },
        onChanged: () => { this.changePage(this.client.authenticated ? 'chat' : 'connect'); if (this.client.authenticated && !this.client.selectedProjectId) { this.showProjects = true; } },
        onError: (error: Error) => { this.errorText = this.safeError(error); }
      })
      if (this.page !== 'settings') { Button() { SymbolGlyph($r('sys.symbol.gearshape')).fontSize(20).fontColor([AppTheme.secondary]) }.id('settings-button').width(44).height(44).backgroundColor(Color.Transparent).accessibilityText('连接与设置').onClick(() => { this.changePage('settings'); }) } else { Blank().width(44) }
    }.id('connection-version-' + this.client.connectionVersion).height(52).width('100%')
  }

  @Builder
  private Connect() {
    Scroll() {
      Column({ space: 24 }) {
        Column({ space: 14 }) {
          SymbolGlyph(this.client.authenticated ? $r('sys.symbol.checkmark_shield') : this.client.hasKnownMac ? $r('sys.symbol.link') : $r('sys.symbol.qrcode')).fontSize(58).fontColor([AppTheme.accent]).margin({ bottom: 8 })
          Text(this.client.authenticated ? '电脑已连接' : this.client.hasKnownMac ? (this.client.recovering ? '正在恢复连接' : this.client.recoveryIssue ? this.client.status : '连接已暂停') : '连接一次，随时接续').fontSize(23).fontWeight(FontWeight.Medium).fontColor(AppTheme.text)
          Text(this.client.authenticated ? '可以从侧栏选择项目和会话，继续你的工作。' : this.client.hasKnownMac ? (this.client.recoveryIssue || '已保存电脑身份，网络恢复后自动连接，无需重新扫码。') : '在电脑上生成配对码，扫描一次即可切换已接入的智能体。').fontSize(14).lineHeight(24).fontColor(AppTheme.secondary).textAlign(TextAlign.Center)
        }.width('100%').padding({ top: 32, bottom: 12 })
        Column({ space: 6 }) {
          if (!this.client.authenticated) { Text('首次使用，请先在电脑安装网关；同一局域网无需部署中继。').fontSize(12).lineHeight(20).fontColor(AppTheme.secondary).width('100%') }
          Row() {
            Button('网关搭建说明').id('gateway-guide-connect').fontSize(14).fontColor(AppTheme.accent).backgroundColor(Color.Transparent).height(44).onClick(() => { this.changePage('gateway-guide'); })
          }.width('100%').padding({ left: 16, right: 16 }).justifyContent(FlexAlign.Center).backgroundColor(AppTheme.subtle).borderRadius(14)
        }.width('100%')
        if (this.client.authenticated) {
          Column({ space: 12 }) {
            Row({ space: 10 }) { SymbolGlyph($r('sys.symbol.link')).fontSize(22).fontColor([AppTheme.text]); Text('电脑').fontSize(17).fontColor(AppTheme.text).layoutWeight(1); Text('端到端加密').fontSize(12).fontColor(AppTheme.accent) }.height(44).width('100%')
            Text(this.client.projects.length + ' 个授权' + this.client.containerName).fontSize(13).fontColor(AppTheme.secondary).width('100%')
            Button('断开连接').id('disconnect-mac').width('100%').height(44).fontColor(AppTheme.error).backgroundColor(Color.Transparent).onClick(() => { this.client.pauseConnection(); })
            Button('返回工作').width('100%').height(48).fontColor(AppTheme.primaryText).backgroundColor(AppTheme.primary).borderRadius(16).onClick(() => { this.changePage(this.client.selectedProjectId ? 'chat' : 'projects'); })
          }.padding(20).width('100%').backgroundColor(AppTheme.subtle).border({ width: 0.6, color: AppTheme.border }).borderRadius(20)
        } else if (this.client.hasKnownMac) {
          Column({ space: 14 }) {
            if (this.client.recovering) { LoadingProgress().width(28).height(28).color(AppTheme.accent) }
            Text(this.client.recoveryIssue || (this.client.recovering ? '正在重新建立安全连接并同步会话，草稿不会丢失。' : '点按恢复连接，接着处理原来的任务。')).fontSize(14).lineHeight(23).fontColor(AppTheme.secondary).width('100%')
            Button('重新连接已配对的电脑').id('reconnect-mac').height(48).width('100%').backgroundColor(AppTheme.surface).fontColor(AppTheme.text).enabled(!this.client.busy).onClick(() => { this.client.reconnect().then(() => { this.errorText = ''; this.changePage('chat'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); })
          }.padding(20).width('100%').backgroundColor(AppTheme.subtle).border({ width: 0.6, color: AppTheme.border }).borderRadius(20)
        } else {
          Column({ space: 16 }) {
            Text('连接 ' + this.client.agentName).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).width('100%')
            Text('yuanma-gateway pair').fontFamily('monospace').fontSize(14).fontColor(AppTheme.link).copyOption(CopyOptions.LocalDevice).padding(14).width('100%').backgroundColor(AppTheme.contentSurface).borderRadius(12)
            Divider().color(AppTheme.contentSurface)
            Text('扫描配对二维码').fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).width('100%')
          }.padding(20).width('100%').backgroundColor(AppTheme.subtle).border({ width: 0.6, color: AppTheme.border }).borderRadius(20)
          if (this.client.hasKnownMac) { Button('重新连接已配对的电脑').height(48).width('100%').backgroundColor(AppTheme.contentSurface).fontColor(AppTheme.text).onClick(() => { this.client.reconnect().then(() => { this.changePage('chat'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); }) }
          Text('端到端加密 · 扫码后自动完成设备配对').fontSize(12).fontColor(AppTheme.secondary).textAlign(TextAlign.Center).width('100%')
        }
        Button('扫码连接电脑').id('scan-connect-computer').width('100%').height(48).fontSize(14).fontColor(AppTheme.primaryText).backgroundColor(AppTheme.primary).borderRadius(16).enabled(this.client.initialized && (!this.client.busy || this.client.recovering) && !this.scanning).onClick(() => { this.scan(); })
        if (this.showComputerSwitch) {
          Column({ space: 8 }) {
            Text('切换到这台电脑？').fontSize(15).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).width('100%')
            Text('扫描到另一台电脑。原电脑的配对、草稿和待确认消息会保留，切回时重新扫码即可。').fontSize(13).lineHeight(20).fontColor(AppTheme.secondary).width('100%')
            Row({ space: 12 }) {
              Button('取消').id('cancel-switch-computer').height(44).fontColor(AppTheme.secondary).backgroundColor(Color.Transparent).onClick(() => { this.showComputerSwitch = false; this.pendingPairMaterial = ''; })
              Button('确认切换').id('confirm-switch-computer').height(44).fontColor(AppTheme.primaryText).backgroundColor(AppTheme.primary).enabled(this.client.initialized && (!this.client.busy || this.client.recovering)).onClick(() => { this.pair(true); })
            }.width('100%').justifyContent(FlexAlign.End)
          }.padding(16).width('100%').backgroundColor(AppTheme.subtle).borderRadius(14)
        }
        Button(this.showPairMaterial ? '收起配对材料输入' : '使用配对材料').id('pair-material-toggle').height(44).fontSize(14).fontColor(AppTheme.secondary).backgroundColor(Color.Transparent).onClick(() => { this.showPairMaterial = !this.showPairMaterial; })
        if (this.showPairMaterial) {
          Column({ space: 12 }) {
            TextInput({ placeholder: '粘贴短时配对材料', text: this.material }).id('pair-material-input').type(InputType.Password).height(48).fontSize(14).fontColor(AppTheme.text).backgroundColor(AppTheme.contentSurface).borderRadius(14).maxLength(8192).onChange((v: string) => { this.material = v; })
            Button('确认身份并连接').id('pair-material-connect').width('100%').height(48).enabled(this.client.initialized && (!this.client.busy || this.client.recovering) && this.material.trim().length > 0).backgroundColor(AppTheme.primary).fontColor(AppTheme.primaryText).onClick(() => { this.pair(); })
          }.width('100%')
        }
        if (this.client.busy) { LoadingProgress().width(28).height(28).color(AppTheme.accent); Text(this.client.detail).fontSize(13).fontColor(AppTheme.secondary).width('100%') }
        Button(this.showConnectionInfo ? '收起连接信息' : '查看连接信息').height(44).fontSize(13).fontColor(AppTheme.secondary).backgroundColor(Color.Transparent).onClick(() => { this.showConnectionInfo = !this.showConnectionInfo; })
        if (this.showConnectionInfo) { Column({ space: 8 }) { Text('电脑身份指纹').fontSize(12).fontColor(AppTheme.secondary); Text(this.client.fingerprint || '尚未固定身份').fontSize(12).fontFamily('monospace').fontColor(AppTheme.text).copyOption(CopyOptions.LocalDevice); Text(this.client.detail).fontSize(12).lineHeight(20).fontColor(AppTheme.secondary) }.padding(16).width('100%').backgroundColor(AppTheme.surface).borderRadius(14).alignItems(HorizontalAlign.Start) }
      }.padding({ top: 8, bottom: 24 }).width('100%')
    }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off)
  }

  @Builder
  private ProjectRows() {
    Scroll() {
      Column({ space: 4 }) {
        // ForEach caches by key; replaced snapshots must invalidate the captured row data.
        ForEach(this.client.projects, (project: ProjectItem) => {
          Row() {
          Button() {
            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.folder')).fontSize(20).fontColor([AppTheme.secondary])
              Column({ space: 4 }) { Text(project.name).fontSize(16).fontColor(AppTheme.text).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }); Text(project.capability === 'control' ? '可执行' : '只读').fontSize(12).fontColor(AppTheme.secondary) }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              if (this.client.selectedProjectId === project.id) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(17).fontColor([AppTheme.accent]) }
            }.height(64).padding({ left: 12, right: 12 }).width('100%')
          }.id('project-' + project.id).type(ButtonType.Normal).layoutWeight(1).height(64).backgroundColor(Color.Transparent).borderRadius(12).enabled(this.client.authenticated && !this.client.busy)
            .onClick(() => { this.openProject(project); })
          if (project.capability === 'control' && this.client.canCreateThread) {
            Button() { SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor([AppTheme.accent]) }.id('new-project-thread-' + project.id).width(44).height(44).padding(0).backgroundColor(Color.Transparent).accessibilityText('在' + project.name + '新建会话').enabled(this.client.authenticated && !this.client.busy).onClick(() => { this.openProject(project); })
          }
          }.width('100%').backgroundColor(this.client.selectedProjectId === project.id ? AppTheme.selected : Color.Transparent).borderRadius(12)
        }, (project: ProjectItem) => JSON.stringify([project.id, project.name, project.capability]))
        if (!this.client.projects.length) { Text(this.client.authenticated ? '电脑尚未授权项目' : '连接电脑后选择项目').fontSize(14).fontColor(AppTheme.secondary).padding(24) }
      }.width('100%')
    }.width('100%').constraintSize({ maxHeight: 420 }).scrollBar(BarState.Off).align(Alignment.TopStart)
  }
  @Builder
  private WorkTab(title: string, index: number) {
    Text(title).id(index === 0 ? 'work-tab-projects' : 'work-tab-recent').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.workTab === index ? AppTheme.text : AppTheme.secondary).textAlign(TextAlign.Center).height(36).width('100%').backgroundColor(this.workTab === index ? AppTheme.subtle : Color.Transparent).borderRadius(12)
  }
  private actionThread(thread: ThreadItem): NavigationThread {
    return this.client.navigation?.recentThreads?.find((t: NavigationThread) => t.id === thread.id) || this.client.navigation?.pinned?.find((t: NavigationThread) => t.id === thread.id) || { id: thread.id, name: thread.name, status: thread.status, projectId: this.client.selectedProjectId };
  }
  private async quickAction(thread: NavigationThread, action: string): Promise<void> {
    this.quickContextId = ''; this.errorText = '';
    if (action === 'rename') { this.renameThread = thread; this.renameText = thread.name; this.showProjects = false; this.showThreadRename = true; return; }
    const request: ThreadManagementRequest = action === 'pin' ? { action: 'pin', pinned: !thread.pinned } : { action: action };
    try { await this.client.manageThread(thread, request); } catch (error) { this.errorText = this.safeError(error as Error); }
  }
  @Builder
  private QuickThreadMenu(thread: NavigationThread) {
    Column({ space: 2 }) {
      ForEach(this.client.threadActions.filter((a: ThreadAction) => ['rename', 'pin', 'archive'].includes(a.action)), (action: ThreadAction) => {
        Button() {
          Row({ space: 12 }) {
            SymbolGlyph(action.action === 'rename' ? $r('sys.symbol.square_and_pencil') : action.action === 'pin' ? $r('sys.symbol.pin') : $r('sys.symbol.archivebox')).fontSize(18).fontColor([AppTheme.secondary])
            Text(action.action === 'pin' && thread.pinned ? (action.activeLabel || action.label) : action.label).fontSize(14).fontColor(AppTheme.text).layoutWeight(1)
          }.padding({ left: 12, right: 12 }).height(44).width('100%')
        }.id('quick-thread-menu-' + action.action).type(ButtonType.Normal).height(44).width('100%').backgroundColor(Color.Transparent).borderRadius(10)
          .enabled(this.client.authenticated && !this.client.busy && (action.action !== 'archive' || thread.status !== 'active')).onClick(() => { this.quickAction(thread, action.action); })
      }, (action: ThreadAction) => action.action)
    }.width(190).padding(6)
  }
  @Builder
  private RenameThreadSheet() {
    Column({ space: 14 }) {
      SheetHeader({ title: '重命名会话', onClose: () => { this.showThreadRename = false; } })
      TextInput({ text: this.renameText, placeholder: '输入会话名称' }).id('quick-thread-name').height(48).fontSize(14).fontColor(AppTheme.text).backgroundColor(AppTheme.subtle).maxLength(80).onChange((value: string) => { this.renameText = value; })
      if (this.errorText) { Text(this.errorText).fontSize(12).fontColor(AppTheme.error).width('100%') }
      Button('保存名称').id('quick-thread-rename-save').height(44).width('100%').fontColor(AppTheme.primaryText).backgroundColor(AppTheme.primary).borderRadius(14).enabled(!this.client.busy && this.renameText.trim().length > 0)
        .onClick(async () => { if (!this.renameThread) { return; } this.errorText = ''; try { await this.client.manageThread(this.renameThread, { action: 'rename', name: this.renameText.trim() }); this.showThreadRename = false; } catch (error) { this.errorText = this.safeError(error as Error); } })
    }.padding({ left: 20, right: 20, top: 18, bottom: 24 }).width('100%')
  }

  @Builder
  private PickerThread(thread: NavigationThread) {
          Button() {
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.message')).fontSize(18).fontColor([AppTheme.secondary])
              Column({ space: 3 }) {
                Text(thread.name).fontSize(14).fontColor(AppTheme.text).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                Text(thread.sectionName || this.client.projects.find((p: ProjectItem) => p.id === thread.projectId)?.name || this.client.containerName + '会话').fontSize(11).fontColor(AppTheme.secondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              if (thread.status === 'active') { LoadingProgress().width(14).height(14).color(AppTheme.accent) }
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(11).fontColor([AppTheme.muted])
            }.padding({ left: 12, right: 12 }).height(56).width('100%')
          }.id('recent-thread-' + thread.id).type(ButtonType.Normal).height(56).width('100%').padding(0).borderRadius(12).backgroundColor(thread.id === this.client.selectedThreadId ? AppTheme.selected : Color.Transparent).enabled(this.client.authenticated && !this.client.busy)
            .priorityGesture(LongPressGesture({ duration: 450, repeat: false }).onAction(() => { if (this.client.threadActions.length && this.client.authenticated) { this.quickContextId = thread.id; } }))
            .bindPopup(this.quickContextId === thread.id, { builder: () => { this.QuickThreadMenu(thread); }, placement: Placement.TopLeft, enableArrow: false, radius: 18, popupColor: AppTheme.surface, backgroundBlurStyle: BlurStyle.NONE, onStateChange: (event: PopupStateChangeParam) => { if (!event.isVisible && this.quickContextId === thread.id) { this.quickContextId = ''; } } })
            .onClick(() => { if (this.quickContextId === thread.id) { return; } this.errorText = ''; this.client.openNavigationThread(thread).then(() => { this.showProjects = false; this.changePage('chat'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); })

  }

  @Builder
  private RecentRows() {
    Scroll() {
      Column({ space: 2 }) {
        ForEach(this.client.navigation?.recentThreads || [], (thread: NavigationThread) => { this.PickerThread(thread) }, (thread: NavigationThread) => JSON.stringify(thread))
        if (!(this.client.navigation?.recentThreads || []).length) { Text(this.client.busy ? '正在同步最近会话…' : this.client.authenticated ? '暂无可访问的最近会话' : '连接电脑后查看最近会话').fontSize(13).fontColor(AppTheme.secondary).padding(24).width('100%').textAlign(TextAlign.Center) }
      }.width('100%')
    }.id('recent-threads-list').width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.TopStart)
  }
  @Builder
  private WorkspaceRows() {
    Scroll() {
      Column({ space: 12 }) {
        ForEach(this.client.navigation?.sections || [], (section: NavigationSection) => {
          Column({ space: 2 }) {
            Row({ space: 8 }) { SymbolGlyph($r('sys.symbol.folder')).fontSize(18).fontColor([AppTheme.secondary]); Text(section.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).layoutWeight(1); if (section.capability === 'none') { Text('未授权').fontSize(11).fontColor(AppTheme.muted) }
              if (section.workspaceId && this.client.canCreateThread) { Button() { SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor([AppTheme.accent]) }.id('new-workspace-thread-' + section.id).width(44).height(44).padding(0).backgroundColor(Color.Transparent).accessibilityText('在' + section.name + '新建会话').enabled(this.client.authenticated && !this.client.busy).onClick(() => { this.createInWorkspace(section); }) }
            }.height(44).padding({ left: 12, right: 12 }).width('100%')
            ForEach(section.threads || [], (thread: NavigationThread) => { this.PickerThread(thread) }, (thread: NavigationThread) => JSON.stringify(thread))
            if (!(section.threads || []).length) { Text(section.capability === 'none' ? '在电脑上授权后查看会话' : '暂无会话').fontSize(12).fontColor(AppTheme.secondary).padding({ left: 12, top: 8, bottom: 8 }).width('100%') }
          }.width('100%')
        }, (section: NavigationSection) => section.id + JSON.stringify(section.threads))
      }.width('100%')
    }.height('100%').width('100%').scrollBar(BarState.Off).align(Alignment.TopStart)
  }

  @Builder
  private ProjectSheet() {
    Column({ space: 10 }) {
      SheetHeader({ title: this.client.navigation?.sections.some((s: NavigationSection) => !!s.workspaceId) ? '选择工作区（＋新建会话）' : '开始工作', onClose: () => { this.showProjects = false; } })
      if (this.errorText) { Text(this.errorText).fontSize(12).fontColor(AppTheme.error).width('100%') }
      Tabs({ index: this.workTab }) {
        TabContent() { if (this.client.selectedAgent === 'deepseek') { this.WorkspaceRows() } else { this.ProjectRows() } }.tabBar(this.WorkTab(this.client.containerName, 0))
        TabContent() { this.RecentRows() }.tabBar(this.WorkTab('最近会话', 1))
      }.id('work-picker-tabs').barMode(BarMode.Fixed).barHeight(44).height(420).width('100%').animationDuration(this.client.reduceMotion ? 0 : 160).onChange((index: number) => { this.workTab = index; })
    }.padding({ left: 20, right: 20, top: 18, bottom: 24 }).width('100%')
  }
  @Builder
  private Projects() { Column({ space: 16 }) { Text('项目').fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).width('100%'); this.ProjectRows() }.layoutWeight(1).width('100%') }
  @Builder
  private Threads() {
    Column({ space: 12 }) {
      Row() {
        Text(this.client.activeContainerName || '会话').fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).layoutWeight(1)
        if (this.client.projects.some((p: ProjectItem) => p.id === this.client.selectedProjectId && p.capability === 'control')) { Button('新任务').height(44).fontSize(14).fontColor(AppTheme.accent).backgroundColor(Color.Transparent).enabled(!this.client.busy).onClick(() => { this.client.createThread().then(() => { this.changePage('chat'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); }) }
      }.width('100%')
      Search({ value: this.threadSearch, placeholder: '搜索当前项目会话' }).height(44).fontColor(AppTheme.text).backgroundColor(AppTheme.surface).borderRadius(14).onChange((v: string) => { this.threadSearch = v; })
      Scroll() {
        Column({ space: 2 }) {
          if (this.client.threads.length === 0) { Text('还没有会话').fontSize(14).fontColor(AppTheme.secondary).padding({ top: 32 }) }
          ForEach(this.client.threads.filter((t: ThreadItem) => t.name.toLowerCase().includes(this.threadSearch.toLowerCase())), (thread: ThreadItem) => {
            Button() { Row({ space: 12 }) { SymbolGlyph($r('sys.symbol.message')).fontSize(18).fontColor([AppTheme.secondary]); Text(thread.name).fontSize(14).fontColor(AppTheme.text).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1); if (thread.status === 'active') { LoadingProgress().height(16).width(16).color(AppTheme.accent) } }.padding(12).width('100%').constraintSize({ minHeight: 56 }) }
              .type(ButtonType.Normal).width('100%').backgroundColor(thread.id === this.client.selectedThreadId ? AppTheme.selected : Color.Transparent).borderRadius(12).enabled(!this.client.busy).priorityGesture(LongPressGesture({ duration: 450, repeat: false }).onAction(() => { if (this.client.threadActions.length && this.client.authenticated) { this.quickContextId = thread.id; } }))
              .bindPopup(this.quickContextId === thread.id, { builder: () => { this.QuickThreadMenu(this.actionThread(thread)); }, placement: Placement.TopLeft, enableArrow: false, radius: 18, popupColor: AppTheme.surface, backgroundBlurStyle: BlurStyle.NONE, onStateChange: (event: PopupStateChangeParam) => { if (!event.isVisible && this.quickContextId === thread.id) { this.quickContextId = ''; } } })
              .onClick(() => { if (this.quickContextId === thread.id) { return; } this.errorText = ''; this.client.selectThread(thread).then(() => { this.changePage('chat'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); })
          }, (thread: ThreadItem) => JSON.stringify(thread))
        }.width('100%')
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off).align(Alignment.TopStart)
    }.layoutWeight(1).width('100%')
  }

  private checklistDone(status: string): boolean { return status === 'done' || status === 'completed'; }

  @Builder
  private Checklist(list: TaskChecklist) {
    Column({ space: 7 }) {
      Column({ space: 2 }) {
        ForEach(list.steps, (step: ChecklistStep) => {
          Row({ space: 10 }) {
            Stack() {
              if (this.checklistDone(step.status)) {
                SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(16).fontColor([AppTheme.secondary])
              } else if (step.status === 'in_progress' && !this.client.reduceMotion) {
                LoadingProgress().width(16).height(16).color(AppTheme.accent)
              } else {
                Circle().width(12).height(12).fill(Color.Transparent).stroke(step.status === 'in_progress' ? AppTheme.accent : AppTheme.secondary).strokeWidth(1)
                if (step.status === 'in_progress') { Circle().width(6).height(6).fill(AppTheme.accent) }
              }
            }.width(20).height(20)
            Text(step.title).fontSize(14).lineHeight(21).fontWeight(step.status === 'in_progress' ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.checklistDone(step.status) ? AppTheme.secondary : AppTheme.text).layoutWeight(1)
          }.padding({ left: 8, right: 8, top: 6, bottom: 6 }).width('100%').borderRadius(9)
            .backgroundColor(step.status === 'in_progress' ? AppTheme.subtle : Color.Transparent)
            .accessibilityGroup(true).accessibilityText((this.checklistDone(step.status) ? '已完成，' : step.status === 'in_progress' ? '进行中，' : '待处理，') + step.title)
        })
      }.padding(6).width('100%').borderRadius(14).backgroundColor(AppTheme.contentSurface)
      if (list.focus) {
        Row({ space: 8 }) {
          Text(list.focus).fontSize(12).lineHeight(17).fontColor(AppTheme.secondary).layoutWeight(1)
          if (list.elapsedSeconds !== undefined) {
            Text(Math.floor(list.elapsedSeconds / 60) + '分' + list.elapsedSeconds % 60 + '秒').fontSize(11).fontColor(AppTheme.secondary)
          }
        }.padding({ left: 6, right: 6 }).width('100%')
      }
    }.width('100%')
  }
  @Builder
  private Chat() {
    Column({ space: 12 }) {
      if (!this.client.authenticated) { Row({ space: 8 }) { SymbolGlyph($r('sys.symbol.wifi_slash')).fontSize(16).fontColor([AppTheme.secondary]); Text(this.client.recovering ? '正在恢复连接 · 草稿已保留' : '离线 · 草稿保留在本机').fontSize(12).fontColor(AppTheme.secondary).layoutWeight(1); Button('连接电脑').height(44).fontSize(13).fontColor(AppTheme.accent).backgroundColor(Color.Transparent).onClick(() => { this.changePage('connect'); }) }.width('100%') }
      if (this.client.approvals.length > 0) { Button('等待你处理 · ' + this.client.approvals.length + ' 项').height(44).width('100%').fontSize(13).fontColor(AppTheme.text).backgroundColor(AppTheme.subtle).borderRadius(12).onClick(() => { this.activeRequestId = this.client.approvals[0].id; this.showRequest = true; }) }
      if (this.client.selectedThreadId && !this.client.runtimeStatusKnown) { Text(this.client.canControlProject ? '桌面实时执行状态未确认' : '仅查看历史 · 实时执行状态未确认').fontSize(12).fontColor(AppTheme.secondary).width('100%') }
      Scroll(this.chatScroll) {
        Column({ space: 10 }) {
          if (this.client.messages.length === 0) { Column({ space: 12 }) { Text(this.client.projects.some((p: ProjectItem) => p.id === this.client.selectedProjectId && p.capability === 'read') ? '查看' + this.client.containerName + '会话' : this.client.requiresWorkspaceThread ? '选择工作区新建会话' : this.client.canCreateThread ? '开始一项任务' : '选择已有会话').fontSize(28).fontWeight(FontWeight.Medium).fontColor(AppTheme.text); Text(this.client.projects.some((p: ProjectItem) => p.id === this.client.selectedProjectId && p.capability === 'read') ? '此' + this.client.containerName + '只读，可从侧栏选择已有会话。' : this.client.requiresWorkspaceThread ? '点击侧栏“新对话”，或工作区右侧的＋新建会话。' : this.client.canCreateThread ? '描述目标、提供上下文，' + this.client.agentName + ' 会在电脑上执行。' : '从侧栏选择 ' + this.client.agentName + ' 的' + this.client.containerName + '和会话，继续工作。').fontSize(14).lineHeight(25).fontColor(AppTheme.secondary) }.padding({ top: 56, bottom: 36 }).width('100%').alignItems(HorizontalAlign.Start) }
          if (this.client.historyCursor.length > 0) { Button('加载较早消息').id('older-messages').height(44).width('100%').fontColor(AppTheme.secondary).backgroundColor(Color.Transparent).enabled(!this.client.busy).onClick(() => { this.client.loadOlder().catch((e: Error) => { this.errorText = this.safeError(e); }); }) }
          TranscriptView({ client: this.client, onViewImage: (ref: ImageReference) => { this.changePage('image'); this.client.readImage(ref).catch((e: Error) => { this.errorText = this.safeError(e); }); }, messages: this.client.messages, reduceMotion: this.client.reduceMotion, threadId: this.client.selectedThreadId, onChanges: (turnId: string) => { this.openChanges(turnId); }, onChatChanged: () => { this.followLatest = true; this.scrollLatest(); }, onRead: (message: MessageView) => { this.client.readMessage(message).then(() => { this.changePage('message'); }).catch((e: Error) => { this.errorText = this.safeError(e); }); } })
          if (this.client.authenticated && this.client.selectedThreadId && this.client.runtime.checklist) {
            this.Checklist(this.client.runtime.checklist!)
          }
          if (this.client.authenticated && this.client.selectedThreadId && this.client.activityTitle && !this.hasActiveExecution()) { ExecutionLabel({ label: this.client.activityTitle, running: true, reduceMotion: this.client.reduceMotion }).id('activity-title').width('100%').padding({ top: 4, bottom: 8 }) }
          if (this.client.changes && (this.client.changes.files.length > 0 || this.client.changes.partial)) { ChangesCard({ review: this.client.changes, compact: !!this.client.currentTurnId, onOpen: () => { this.openChanges(this.client.changes!.turnId); } }) }
          ForEach(this.client.queueMessages, (message: SnapshotMessage, index: number) => {
            QueuedMessageCard({ message: message, queuePosition: index + 1, preview: message.preview || (message.id === this.client.lastSubmissionId ? this.client.lastPendingText : ''), canCancel: this.client.canExecute && !this.client.busy, canSteer: this.client.capabilities.steer && this.client.canExecute && !this.client.busy && !!this.client.currentTurnId && !this.client.waiting,
              onCancel: () => { this.client.cancelQueued(message.id).catch((e: Error) => { this.errorText = this.safeError(e); }); }, onSteer: () => { this.client.steer(this.client.currentTurnId, message.id).catch((e: Error) => { this.errorText = this.safeError(e); }); } })
          }, (message: SnapshotMessage, index: number) => JSON.stringify([message.id, message.state, message.error, message.preview, index, this.client.currentTurnId, this.client.canExecute, this.client.busy]))
          if (this.client.lastMessageState === 'unknown' && !this.client.queueMessages.some((m: SnapshotMessage) => m.id === this.client.lastSubmissionId || m.client_id === this.client.lastSubmissionId)) { Text('发送结果待核对，请保留草稿。恢复连接后按原消息确认，不会自动重发。').fontSize(13).lineHeight(22).fontColor(AppTheme.secondary).padding(14).width('100%').backgroundColor(AppTheme.surface).borderRadius(14) }
        }.padding({ bottom: 10 }).width('100%').onAreaChange((_old: Area, area: Area) => { this.contentHeight = Number(area.height); if (this.followLatest) { this.scrollLatest(); } })
      }.layoutWeight(1).scrollBar(BarState.Off).align(Alignment.TopStart).width('100%')
        .onAreaChange((_old: Area, area: Area) => { this.chatHeight = Number(area.height); if (this.followLatest) { this.scrollLatest(); } })
        .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.followLatest = false; } })
        .onScrollStop(() => { this.followLatest = this.chatScroll.isAtEnd(); })
        .onDisAppear(() => { this.chatHeight = 0; this.contentHeight = 0; })
      if (!this.followLatest && this.client.messages.length > 0) { Button('回到最新').id('latest-message').height(44).fontSize(13).fontColor(AppTheme.text).backgroundColor(AppTheme.surface).onClick(() => { this.followLatest = true; this.scrollLatest(); }) }
      Column({ space: 4 }) {
        if (this.submitting) { Text('正在提交…').id('submission-feedback').fontSize(11).fontColor(AppTheme.secondary).padding({ left: 6 }).width('100%') }
        else if (this.client.lastMessageState === 'unknown') { Text('发送结果待确认 · 正在核对，请勿重复发送').id('submission-feedback').fontSize(11).fontColor(AppTheme.secondary).padding({ left: 6 }).width('100%') }
        else if (this.client.queueMessages.length > 0) { Text('已提交 · ' + this.client.queueMessages.length + ' 条等待处理，点此查看').id('submission-feedback').fontSize(11).fontColor(AppTheme.secondary).padding({ left: 6 }).width('100%').onClick(() => { this.followLatest = true; this.scrollLatest(); }) }
        if (this.client.attachments.length > 0) {
          Scroll() { Row({ space: 8 }) { ForEach(this.client.attachments, (item: DraftImage) => {
            Stack({ alignContent: Alignment.BottomStart }) {
              if (item.name) {
                Column({ space: 5 }) { Text('文件').fontSize(11).fontColor(AppTheme.secondary); Text(item.name).fontSize(12).fontColor(AppTheme.text).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }); Text(Math.ceil(item.size / 1024) + ' KB').fontSize(10).fontColor(AppTheme.secondary) }.width(80).height(80).padding(6).justifyContent(FlexAlign.Center).backgroundColor(AppTheme.codeSurface).borderRadius(10).accessibilityText('待发送文件：' + item.name)
              } else {
              Button() { Image(item.uri).width(80).height(80).objectFit(ImageFit.Cover).borderRadius(10).border({ width: 0.6, color: AppTheme.subtle }) }.id('draft-image-' + item.id).type(ButtonType.Normal).width(80).height(80).padding(0).backgroundColor(AppTheme.codeSurface).borderRadius(10).accessibilityText('预览待发送图片').onClick(() => { this.client.imageUri = item.uri; this.client.imageLabel = '待发送图片'; this.client.imageLoading = false; this.changePage('image'); })
              }
              Button() { Stack() { Circle().fill(AppTheme.text).width(22).height(22); SymbolGlyph($r('sys.symbol.xmark')).fontSize(11).fontColor([AppTheme.contentSurface]) } }.id('remove-draft-image-' + item.id).type(ButtonType.Normal).width(44).height(44).padding(0).position({ x: 58, y: 0 }).backgroundColor(Color.Transparent).accessibilityText(item.name ? '移除文件：' + item.name : '移除这张待发送图片').enabled(!this.client.busy).onClick(() => { this.client.removeImage(item.id).catch((e: Error) => { this.errorText = this.safeError(e); }); })
            }.width(96).height(96)
          }, (item: DraftImage) => item.id) }.constraintSize({ minWidth: '100%' }).justifyContent(FlexAlign.Start) }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).height(96).width('100%').align(Alignment.Start)
          if (this.client.uploadProgress >= 0) { Text('正在上传附件 · ' + this.client.uploadProgress + '%').fontSize(11).fontColor(AppTheme.secondary).width('100%') }
        }
        if (this.client.capabilities.permissions && this.client.permissionNotice) {
          Button() { Row({ space: 8 }) { Text(this.client.permissionNotice).fontSize(12).lineHeight(18).fontColor(AppTheme.warningText).layoutWeight(1); Text('设置权限').fontSize(12).fontColor(AppTheme.text) }.width('100%') }
            .id('composer-permission-notice').type(ButtonType.Normal).width('100%').constraintSize({ minHeight: 44 }).padding({ left: 4, right: 4 }).backgroundColor(Color.Transparent).enabled(!this.client.busy).onClick(() => { this.showPermissions = true; })
        }
        if (this.client.references.length > 0) { Scroll() { Row({ space: 8 }) { ForEach(this.client.references, (ref: ExtensionItem) => { Button() { Row({ space: 6 }) { ExtensionIcon({ client: this.client, item: ref, appearance: this.client.appearance, revision: this.client.extensionIconVersion, iconSize: 16 }); Text((ref.kind === 'skill' ? '/' : '@') + ref.name).fontSize(12).fontColor(AppTheme.text).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }); SymbolGlyph($r('sys.symbol.xmark')).fontSize(10).fontColor([AppTheme.secondary]) }.padding({ left: 10, right: 10 }).height(32) }.id('remove-reference-' + ref.id).type(ButtonType.Normal).height(44).constraintSize({ maxWidth: 190 }).padding(0).backgroundColor(AppTheme.contentSurface).borderRadius(12).enabled(!this.client.busy).onClick(() => { this.client.toggleReference(ref).catch((e: Error) => { this.errorText = this.safeError(e); }); }) }, (ref: ExtensionItem) => JSON.stringify(ref)) } }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).height(44).width('100%') }
        Stack({ alignContent: Alignment.TopStart }) {
        TextArea({ text: this.client.draft, placeholder: this.client.projects.some((p: ProjectItem) => p.id === this.client.selectedProjectId && p.capability === 'read') ? '只读项目 · 可保留草稿' : this.client.showSuggestion ? this.client.suggestionText : '与 ' + this.client.agentName + ' 协作' }).id('composer-draft').onClick(() => { this.composerMenuVersion++; }).onChange((value: string) => { this.client.updateDraft(value).catch(() => { this.errorText = '草稿保存失败，请保留输入内容'; }); })
          .height(48).fontSize(14).fontStyle(FontStyle.Normal).lineHeight(20).placeholderFont({ size: 14, style: this.client.showSuggestion ? FontStyle.Italic : FontStyle.Normal }).fontColor(AppTheme.text).placeholderColor(this.client.showSuggestion ? AppTheme.suggestionInk : AppTheme.secondary).backgroundColor(Color.Transparent).padding({ left: 6, right: this.client.showSuggestion ? 54 : 6, top: 4, bottom: 4 })
          if (this.client.capabilities.extensions || this.client.agentCommands.length > 0) {
          MentionControls({ client: this.client, draft: this.client.draft, composerMenuVersion: this.composerMenuVersion, catalogScope: this.client.fingerprint + ':' + this.client.selectedProjectId + ':' + this.client.selectedThreadId + ':' + this.client.connectionVersion + ':' + this.client.busy }).position({ x: 0, y: 0 })
          }
          if (this.client.showSuggestion) { Row() { Blank().layoutWeight(1); Button('采用').id('accept-suggestion').width(44).height(44).padding(0).fontSize(11).fontColor(AppTheme.accent).backgroundColor(Color.Transparent).accessibilityText('采用下一步建议并填入草稿').enabled(!this.client.busy).onClick(() => { this.client.acceptSuggestion().catch((e: Error) => { this.errorText = this.safeError(e); }); }) }.width('100%').height(48).hitTestBehavior(HitTestMode.Transparent) }
        }.height(48).width('100%')
        if (this.client.capabilities.suggestions && this.client.nextSuggestionEnabled && this.client.selectedThreadId && !this.client.currentTurnId && !this.client.hasDraftContent && this.client.canExecute && (this.client.suggestionState === 'generating' || this.client.suggestionState === 'unavailable')) { Text(this.client.suggestionState === 'generating' ? '正在准备下一步建议…' : '暂未提供下一步建议').id('prediction-status').fontSize(10).fontColor(AppTheme.muted).padding({ left: 6 }).width('100%') }
        Row() {
          Row({ space: 0 }) {
          if (this.client.capabilities.images || this.client.capabilities.files) {
          Button() { SymbolGlyph($r('sys.symbol.plus')).fontSize(21).fontColor([AppTheme.secondary]) }.id('attach-menu').width(40).height(44).padding(0).backgroundColor(Color.Transparent).accessibilityText('添加图片或文件').enabled(this.client.canExecute && !this.client.busy && this.client.attachments.length < this.client.uploadLimits.maxAttachments).onClick(() => { this.showAttachmentChoices = !this.showAttachmentChoices; })
            .bindPopup(this.showAttachmentChoices, { builder: this.AttachmentChoices, placement: Placement.TopLeft, enableArrow: false, radius: 18, popupColor: AppTheme.surface, onStateChange: (event: PopupStateChangeParam) => { if (!event.isVisible) { this.showAttachmentChoices = false; } } })
          }
          if (this.client.capabilities.permissions) {
          Button() { SymbolGlyph($r('sys.symbol.checkmark_shield')).fontSize(18).fontColor([this.client.permissionConfirmation(this.client.permissionMode) ? AppTheme.warning : AppTheme.secondary]) }.id('permission-selector').height(44).width(40).padding(0).accessibilityText('执行策略：' + this.client.permissionLabel).backgroundColor(Color.Transparent).enabled(this.client.authenticated && !this.client.requiresWorkspaceThread).onClick(() => { this.showPermissions = true; })
          }
          if (this.client.agentCommands.length > 0 && this.client.selectedThreadId) { RuntimeControls({ client: this.client }) }
          }.height(44)
          Blank().layoutWeight(1)
          Row({ space: 0 }) {
          if (this.client.capabilities.modelSettings) {
          ModelControls({ client: this.client }).width(Math.min(180, Math.max(96, this.viewportWidth - (this.client.hasAgentMode ? 216 : 180))))
          }
          if (this.client.currentTurnId.length > 0 && !this.client.hasDraftContent) {
            Button() { Stack() { Circle().width(32).height(32).fill(AppTheme.text); SymbolGlyph($r('sys.symbol.square_fill')).fontSize(12).fontColor([AppTheme.contentSurface]) } }.width(44).height(44).padding(0).backgroundColor(Color.Transparent).id('stop-turn').accessibilityText('停止当前任务').enabled(this.client.canExecute && !this.client.busy).onClick(() => { this.client.stop().catch((e: Error) => { this.errorText = this.safeError(e); }); })
          } else {
            Button() { Stack() { Circle().width(32).height(32).fill(AppTheme.text); SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(16).fontColor([AppTheme.contentSurface]) } }.width(44).height(44).padding(0).backgroundColor(Color.Transparent).id('send-message').accessibilityText('发送任务').enabled(this.client.canExecute && !this.client.busy && this.client.hasDraftContent)
              .onClick(() => { if (this.submitting) { return; } this.errorText = ''; this.submitting = true; this.client.send(this.client.selectedProjectId, this.client.selectedThreadId, this.client.draft).then(() => { this.followLatest = true; this.scrollLatest(); }).catch((e: Error) => { this.errorText = this.safeError(e) || '连接正在恢复，草稿或发送结果已保留，正在核对'; }).finally(() => { this.submitting = false; }); })
          }
          }.height(44)
        }.width('100%')
      }.padding(10).width('100%').backgroundColor(this.client.reduceTransparency ? AppTheme.inputSurface : AppTheme.inputGlass).backgroundBlurStyle(this.client.reduceTransparency ? BlurStyle.NONE : BlurStyle.COMPONENT_REGULAR).border({ width: 0.7, color: AppTheme.subtle }).borderRadius(24)
    }.id('chat-context-' + this.client.selectedThreadId).width('100%').layoutWeight(1)
  }

  @Builder
  private AttachmentChoices() {
    Column({ space: 0 }) {
      if (this.client.capabilities.images) {
        Button() { Row({ space: 10 }) { SymbolGlyph($r('sys.symbol.ohos_photo')).fontSize(19).fontColor([AppTheme.secondary]); Text('图片').fontSize(14).fontColor(AppTheme.text) }.width('100%') }.id('attach-image').type(ButtonType.Normal).height(44).width('100%').padding({ left: 12, right: 12 }).backgroundColor(Color.Transparent).borderRadius(10).accessibilityText('从相册添加图片').onClick(() => { this.showAttachmentChoices = false; this.errorText = ''; this.client.pickImages().catch((e: Error) => { this.errorText = this.safeError(e); }); })
      }
      if (this.client.capabilities.files) {
        Button() { Row({ space: 10 }) { SymbolGlyph($r('sys.symbol.doc_text')).fontSize(19).fontColor([AppTheme.secondary]); Text('文件').fontSize(14).fontColor(AppTheme.text) }.width('100%') }.id('attach-file').type(ButtonType.Normal).height(44).width('100%').padding({ left: 12, right: 12 }).backgroundColor(Color.Transparent).borderRadius(10).accessibilityText('添加文档或文本文件').onClick(() => { this.showAttachmentChoices = false; this.errorText = ''; this.client.pickFiles().catch((e: Error) => { this.errorText = this.safeError(e); }); })
      }
    }.width(168).padding(6)
  }

  @Builder
  private ActiveSheet() { if (this.showThreadRename) { this.RenameThreadSheet() } else if (this.showPermissions) { PermissionPanel({ client: this.client, onClose: () => { this.showPermissions = false; }, onHandled: () => { this.showPermissions = false; } }) } else if (this.showProjects) { this.ProjectSheet() } else { this.RequestSheet() } }

  @Builder
  private RequestSheet() {
    Column() {
      ForEach(this.client.approvals.filter((a: ApprovalItem) => a.id === this.activeRequestId), (a: ApprovalItem) => { RequestPanel({ client: this.client, request: a, onClose: () => { this.showRequest = false; }, onHandled: () => { this.showRequest = false; } }) }, (a: ApprovalItem) => JSON.stringify(a))
      if (!this.client.approvals.some((a: ApprovalItem) => a.id === this.activeRequestId)) { SheetHeader({ title: '请求已处理', onClose: () => { this.showRequest = false; } }); Text('请求已处理或已失效').fontSize(14).fontColor(AppTheme.secondary).padding(24); Button('返回会话').height(44).onClick(() => { this.showRequest = false; }) }
    }.width('100%')
  }

  @Builder
  private Settings() { SettingsPanel({ client: this.client, onNavigate: (page: string) => { this.changePage(page); } }) }

  @Builder
  private MainContent() {
    Column({ space: 10 }) {
      this.Header()
      if (this.client.authenticated && this.client.gatewayUpdateVersion && this.page !== 'gateway-update' && this.page !== 'gateway-guide') {
        Button('网关 ' + this.client.gatewayUpdateVersion + ' 可更新 · 查看更新方法')
          .width('100%').fontColor(AppTheme.accent).backgroundColor(AppTheme.subtle)
          .onClick(() => { this.changePage('gateway-update'); })
      }
      if (this.errorText.length > 0 || this.syncErrorText.length > 0) { Row({ space: 8 }) { Text(this.errorText || this.syncErrorText).fontSize(13).fontColor(AppTheme.error).lineHeight(21).layoutWeight(1); Button() { SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([AppTheme.error]) }.width(44).height(44).backgroundColor(Color.Transparent).accessibilityText('关闭错误提示').onClick(() => { this.errorText = ''; this.syncErrorText = ''; }) }.id('error-banner').padding({ left: 14, right: 4 }).width('100%').backgroundColor(AppTheme.errorSurface).borderRadius(14) }
      if (this.page === 'connect') { this.Connect() }
      else if (this.page === 'gateway-update') { GatewayGuide({ updateOnly: true }) }
      else if (this.page === 'gateway-guide') { GatewayGuide() }
      else if (this.page === 'projects') { this.Projects() }
      else if (this.page === 'threads') { this.Threads() }
      else if (this.page === 'chat') { this.Chat() }
      else if (this.page === 'diff') { DiffViewer({ client: this.client }) }
      else if (this.page === 'image') { ImageViewer({ uri: this.client.imageUri, loading: this.client.imageLoading, progress: this.client.imageProgress, reduceMotion: this.client.reduceMotion }) }
      else if (this.page === 'message') {
        Column({ space: 12 }) {
          Row() { Text(this.client.readingMore ? '已加载部分内容' : '已加载全部内容').fontSize(12).fontColor(AppTheme.secondary).layoutWeight(1); Text(this.client.readingOffset + ' / ' + this.client.readingTotal + ' 字符').fontSize(12).fontColor(AppTheme.secondary) }.height(32).width('100%')
          Scroll() { Column() { if (this.client.readingMarkdown) { MarkdownBody({ text: this.client.readingChunks.join('') }) } else { ForEach(this.client.readingChunks, (chunk: string) => { Text(chunk).fontSize(14).lineHeight(20).fontFamily('monospace').fontColor(AppTheme.text).width('100%').copyOption(CopyOptions.LocalDevice) }, (_chunk: string, index: number) => String(index)) } }.width('100%').padding(14).backgroundColor(AppTheme.contentSurface).borderRadius(14) }.layoutWeight(1).align(Alignment.TopStart).width('100%')
          Text('长按选中并复制已加载内容').fontSize(12).fontColor(AppTheme.muted).width('100%')
          if (this.client.readingMore) { Button(this.client.busy ? '正在加载…' : '继续加载').id('continue-reading').height(48).width('100%').fontColor(AppTheme.text).backgroundColor(AppTheme.surface).borderRadius(16).enabled(!this.client.busy).onClick(() => { this.client.readNextChunk().catch((e: Error) => { this.errorText = this.safeError(e); }); }) }
        }.layoutWeight(1).width('100%')
      }
      else { this.Settings() }
    }.padding({ left: 20, right: 20, top: 8, bottom: 10 }).height('100%').width('100%').backgroundColor(AppTheme.background)
  }
  build() {
    SideBarContainer(this.wideScreen ? SideBarContainerType.Embed : SideBarContainerType.Overlay) {
      NavigationDrawer({ client: this.client, agentKind: this.client.selectedAgent, reduceTransparency: this.client.reduceTransparency, embedded: true, onNavigate: (page: string) => { this.navigateFromSidebar(page); } }).zIndex(1)
      Stack({ alignContent: Alignment.TopStart }) {
        this.MainContent()
        if (!this.wideScreen && this.sidebarOpen) {
          // The native sidebar paints an opaque backing; overlay the mobile drawer after the page so blur samples real content.
          Blank().width('100%').height('100%').backgroundColor(AppTheme.scrim).transition(TransitionEffect.OPACITY).onClick(() => { this.setSidebar(false); })
          NavigationDrawer({ client: this.client, agentKind: this.client.selectedAgent, reduceTransparency: this.client.reduceTransparency, onNavigate: (page: string) => { this.navigateFromSidebar(page); } })
            .width(Math.min(340, Math.max(280, this.viewportWidth * 0.76))).height('100%').transition(TransitionEffect.move(TransitionEdge.START))
        }
      }.width('100%').height('100%')
    }.showSideBar(this.wideScreen && this.sidebarOpen).showControlButton(false).sideBarWidth(300).minSideBarWidth(260).maxSideBarWidth(340).minContentWidth(280).autoHide(false)
      .onAreaChange((_old: Area, area: Area) => { this.resizeWorkspace(area); })
      .height('100%').width('100%').backgroundColor(AppTheme.background)
      .linearGradientBlur(this.client.reduceMotion ? 0 : this.foldBlur, { fractionStops: [[0, 0], [0, 0.5], [1, 1]], direction: this.foldOpening ? GradientDirection.Right : GradientDirection.Left })
      .bindSheet(this.showProjects || this.showRequest || this.showPermissions || this.showThreadRename, this.ActiveSheet, { height: SheetSize.FIT_CONTENT, dragBar: true, showClose: false, backgroundColor: AppTheme.fallbackColor(this.client.reduceTransparency), systemMaterial: AppTheme.material(this.client.reduceTransparency), blurStyle: AppTheme.fallbackBlur(this.client.reduceTransparency), onDisappear: () => { this.showProjects = false; this.showRequest = false; this.showPermissions = false; this.showThreadRename = false; } })
  }

}
