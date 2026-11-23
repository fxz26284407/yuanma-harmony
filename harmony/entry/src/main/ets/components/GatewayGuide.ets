import { pasteboard } from '@kit.BasicServicesKit';
import { AppTheme } from '../theme/AppTheme';
import { GATEWAY_UPDATE_COMMAND, MIN_GATEWAY_VERSION } from '../model/GatewayCompatibility';

@Component
export struct GatewayGuide {
  updateOnly: boolean = false;
  private copy(command: string): void {
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, command))
      .then(() => { this.getUIContext().getPromptAction().showToast({ message: '命令已复制' }); })
      .catch(() => { this.getUIContext().getPromptAction().showToast({ message: '复制失败，请重试' }); });
  }
  @Builder
  private Command(title: string, command: string, hint: string) {
    Column({ space: 10 }) {
      Row() {
        Text(title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).layoutWeight(1)
        Button('复制命令').height(44).fontSize(12).fontColor(AppTheme.accent).backgroundColor(Color.Transparent).accessibilityText('复制' + title + '命令').onClick(() => { this.copy(command); })
      }.width('100%')
      Text(command).fontFamily('monospace').fontSize(13).lineHeight(22).fontColor(AppTheme.text).copyOption(CopyOptions.LocalDevice).width('100%').padding(12).backgroundColor(AppTheme.codeSurface).borderRadius(12)
      Text(hint).fontSize(12).lineHeight(20).fontColor(AppTheme.secondary).width('100%')
    }.padding(16).width('100%').backgroundColor(AppTheme.subtle).borderRadius(16)
  }
  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.updateOnly) {
          this.Command('1. 在电脑终端更新网关', GATEWAY_UPDATE_COMMAND, '使用安装网关的同一用户执行。')
          this.Command('2. 重启网关', 'yuanma-gateway restart', '重启后手机会短暂断开，重新连接即可沿用原配对。')
        } else {
        Text('在电脑终端依次执行').fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppTheme.text).width('100%')
        Text('需要 macOS 或 Windows 11 x64、Node.js 22，以及已登录的桌面智能体。手机和电脑在同一局域网可直接配对，跨网络可使用自建中继。最低网关版本 ' + MIN_GATEWAY_VERSION + '。').fontSize(13).lineHeight(22).fontColor(AppTheme.secondary).width('100%')
        this.Command('1. 安装网关', GATEWAY_UPDATE_COMMAND, '已有网关也可执行这条命令升级。使用当前登录用户安装和运行，不使用 sudo 或管理员终端。')
        this.Command('2. 首次初始化', 'yuanma-gateway init', '按终端提示选择项目和连接方式。中继地址留空即可使用局域网；多个网卡时选择手机可访问的 IP。已有配置会保留。')
        this.Command('3A. 局域网配对', 'yuanma-gateway pair', '会自动启动网关。用本 App 的“扫码连接电脑”扫描终端二维码，再按终端提示完成配对。')
        this.Command('3B. 跨网络配对（自建中继）', 'yuanma-gateway pair --relay-url wss://relay.example.com', '先部署中继并配置支持 WebSocket 的公网 WSS 入口。将示例域名换成自己的中继域名，在电脑上执行命令。首次使用选“扫码连接电脑”，已配对选“扫码更新连接地址”，扫描新二维码。')
        Hyperlink('https://github.com/fxz26284407/yuanma-gateway#中继部署直接拉取-docker-hub-镜像', '查看中继 Docker 部署说明').color(AppTheme.accent)
        Text('Codex：Mac 沿用与桌面共用的 app-server 入口，默认路径为 ~/.local/share/yuanma/shared/app-server.sock。Windows 首次使用需准备桌面共享桥，之后从开始菜单 Codex - Yuanma 打开桌面。').fontSize(12).lineHeight(20).fontColor(AppTheme.secondary).width('100%')
        this.Command('Windows Codex 首次准备', "& (Join-Path (npm root -g) '@fxz26284407/yuanma-gateway/scripts/windows-codex.ps1') -PrepareOnly", '打开已登录的 Codex 桌面后执行一次；完成后正常退出桌面，再从开始菜单 Codex - Yuanma 打开。')
        this.Command('更新后重启', 'yuanma-gateway restart', '已有安装升级后执行。需要重新生成连接二维码时，再执行 yuanma-gateway pair。')
        }
      }.padding({ top: 12, bottom: 24 }).width('100%').alignItems(HorizontalAlign.Start)
    }.id('gateway-guide-content').width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Auto)
  }
}
