part of 'i18n.dart';

const _translations = <String, ({String en, String ja, String ko})>{
  '地址要填 http(s) 链接，或指向本地存在的 .m3u / .m3u8 / .txt / .py / .php 文件': (
    en: 'Enter an http(s) URL or an existing local .m3u / .m3u8 / .txt / .py / .php file',
    ja: 'http(s) URL または既存のローカル .m3u / .m3u8 / .txt / .py / .php ファイルを指定してください',
    ko: 'http(s) 주소 또는 로컬 .m3u / .m3u8 / .txt / .py / .php 파일을 입력하세요',
  ),
  '本机只支持 http(s) 订阅地址，本地列表与 .py/.php 脚本要在桌面端使用': (
    en: 'Only http(s) URLs are supported on this device; local files and .py/.php scripts require desktop',
    ja: 'この端末では http(s) URL のみ対応しています。ローカルリストや .py/.php スクリプトはデスクトップ版をご利用ください',
    ko: '이 기기에서는 http(s) 주소만 지원하며 로컬 목록과 .py/.php 스크립트는 데스크톱에서 사용할 수 있습니다',
  ),
  '要先填一个 http(s) 网页地址，或本地存在的 .txt / .m3u 文件': (
    en: 'Enter an http(s) web URL or an existing local .txt / .m3u file first',
    ja: '先に http(s) ウェブ URL または既存のローカル .txt / .m3u ファイルを入力してください',
    ko: '먼저 http(s) 웹 주소 또는 로컬 .txt / .m3u 파일을 입력하세요',
  ),
  '要先填一个 http(s) 网页地址': (
    en: 'Enter an http(s) web URL first',
    ja: '先に http(s) ウェブ URL を入力してください',
    ko: '먼저 http(s) 웹 주소를 입력하세요',
  ),
  '这个页面里没读到 .m3u / .m3u8 结尾的订阅地址': (
    en: 'No .m3u / .m3u8 playlist URL found on this page',
    ja: 'このページから .m3u / .m3u8 のプレイリスト URL が見つかりませんでした',
    ko: '이 페이지에서 .m3u / .m3u8 재생목록 주소를 찾지 못했습니다',
  ),
  '读这个页面失败：{reason}': (
    en: 'Failed to read page: {reason}',
    ja: 'ページの読み込みに失敗しました: {reason}',
    ko: '페이지 읽기 실패: {reason}',
  ),
  '先填要搜的台名': (
    en: 'Enter a channel name to search',
    ja: '検索するチャンネル名を入力してください',
    ko: '검색할 채널 이름을 입력하세요',
  ),
  '索引地址要填 http(s) 链接，或指向本地存在的 .m3u / .m3u8 / .txt 文件': (
    en: 'Index URL must be an http(s) link or an existing local .m3u / .m3u8 / .txt file',
    ja: 'インデックス URL は http(s) リンクまたは既存のローカル .m3u / .m3u8 / .txt ファイルを指定してください',
    ko: '인덱스 주소는 http(s) 링크 또는 로컬 .m3u / .m3u8 / .txt 파일이어야 합니다',
  ),
  '索引地址要填 http(s) 链接': (
    en: 'Index URL must be an http(s) link',
    ja: 'インデックス URL は http(s) リンクを指定してください',
    ko: '인덱스 주소는 http(s) 링크여야 합니다',
  ),
  '这份索引里没有台名对上「{keyword}」的频道': (
    en: 'No channel matching "{keyword}" in this index',
    ja: 'このインデックスに「{keyword}」に一致するチャンネルはありません',
    ko: '이 인덱스에 "{keyword}"와 일치하는 채널이 없습니다',
  ),
  '这份索引里一条频道都没有': (
    en: 'No channels found in this index',
    ja: 'このインデックスにはチャンネルがありません',
    ko: '이 인덱스에 채널이 하나도 없습니다',
  ),
  '取索引列表失败：{error}': (
    en: 'Failed to fetch index: {error}',
    ja: 'インデックスの取得に失敗しました: {error}',
    ko: '인덱스 목록 가져오기 실패: {error}',
  ),
  '先勾选要接入的频道': (
    en: 'Select channels to import first',
    ja: '先に取り込むチャンネルを選択してください',
    ko: '먼저 가져올 채널을 선택하세요',
  ),
  '索引接入': (
    en: 'Index Import',
    ja: 'インデックス取込',
    ko: '인덱스 가져오기',
  ),
  '索引接入（{count} 台）': (
    en: 'Index Import ({count} ch)',
    ja: 'インデックス取込（{count} 件）',
    ko: '인덱스 가져오기 ({count}개)',
  ),
  '接入失败：{error}': (
    en: 'Import failed: {error}',
    ja: '取込に失敗しました: {error}',
    ko: '가져오기 실패: {error}',
  ),
  '源列表目录用不了（{dir}）：{msg}；这次先存到默认目录': (
    en: 'Playlist directory unavailable ({dir}): {msg}; saved to default directory instead',
    ja: '保存先フォルダを使用できません（{dir}）: {msg}。今回は既定のフォルダに保存します',
    ko: '재생목록 폴더를 사용할 수 없습니다 ({dir}): {msg}. 기본 폴더에 저장합니다',
  ),
  '索引列表没搬到 {path}：{msg}': (
    en: 'Failed to move index playlists to {path}: {msg}',
    ja: 'インデックスリストを {path} に移動できませんでした: {msg}',
    ko: '인덱스 목록을 {path}(으)로 이동하지 못했습니다: {msg}',
  ),
  '检测失败': (
    en: 'Check failed',
    ja: 'チェック失敗',
    ko: '확인 실패',
  ),
  '本机脚本服务当前没运行（端口 {port}），先在脚本工作区点「启动」。原始原因：{raw}': (
    en: 'Local script service is not running (port {port}). Start it in the script panel first. Details: {raw}',
    ja: 'ローカルスクリプトサービスが起動していません（ポート {port}）。先に「起動」を押してください。詳細: {raw}',
    ko: '로컬 스크립트 서비스가 실행 중이 아닙니다 (포트 {port}). 먼저 시작하세요. 원인: {raw}',
  ),
  '未记录': (
    en: 'not recorded',
    ja: '未記録',
    ko: '기록 없음',
  ),
  '本机端口没监听（{host}）。原始原因：{raw}': (
    en: 'Local port is not listening ({host}). Details: {raw}',
    ja: 'ローカルポートが待ち受けていません（{host}）。詳細: {raw}',
    ko: '로컬 포트가 수신 대기 중이 아닙니다 ({host}). 원인: {raw}',
  ),
  '节目单 {url} 失败：{error}': (
    en: 'EPG {url} failed: {error}',
    ja: '番組表 {url} 失敗: {error}',
    ko: '편성표 {url} 실패: {error}',
  ),
  '文件已不存在：{path}': (
    en: 'File no longer exists: {path}',
    ja: 'ファイルが存在しません: {path}',
    ko: '파일이 존재하지 않습니다: {path}',
  ),
  '订阅：新增 {added} 个，更新 {updated} 个': (
    en: 'Sources: {added} added, {updated} updated',
    ja: 'ソース: {added} 件追加、{updated} 件更新',
    ko: '소스: {added}개 추가, {updated}개 업데이트',
  ),
  '节目单地址：{count} 条': (
    en: 'EPG URLs: {count}',
    ja: 'EPG URL: {count} 件',
    ko: '편성표 주소: {count}개',
  ),
  '脚本服务：{count} 个': (
    en: 'Script services: {count}',
    ja: 'スクリプトサービス: {count} 件',
    ko: '스크립트 서비스: {count}개',
  ),
  '脚本服务：{count} 个没登记，本机不能运行 .py/.php 脚本': (
    en: 'Script services: {count} skipped (.py/.php scripts not supported on this device)',
    ja: 'スクリプトサービス: {count} 件未登録（この端末では .py/.php を実行できません）',
    ko: '스크립트 서비스: {count}개 건너뜀 (이 기기에서는 .py/.php 실행 불가)',
  ),
  '手动改好的地址：落上 {count} 条': (
    en: 'Custom stream URLs applied: {count}',
    ja: '手動変更した URL を適用: {count} 件',
    ko: '수동 변경 주소 적용: {count}개',
  ),
  '，还有 {count} 条要在刷新订阅后再导一次': (
    en: ', {count} more need re-import after refreshing sources',
    ja: '、残り {count} 件はソース更新後に再インポートしてください',
    ko: ', 나머지 {count}개는 소스 새로고침 후 다시 가져와야 합니다',
  ),
  '收藏：{count} 个': (
    en: 'Favorites: {count}',
    ja: 'お気に入り: {count} 件',
    ko: '즐겨찾기: {count}개',
  ),
  '隐藏的台：{count} 个': (
    en: 'Hidden channels: {count}',
    ja: '非表示チャンネル: {count} 件',
    ko: '숨긴 채널: {count}개',
  ),
  '分组改名与顺序：{count} 组': (
    en: 'Group renames & order: {count}',
    ja: 'グループ名・並び順: {count} 件',
    ko: '그룹 이름 및 순서: {count}개',
  ),
  '单台改的分组：{count} 台': (
    en: 'Channel group overrides: {count}',
    ja: '個別グループ変更: {count} 件',
    ko: '개별 채널 그룹 변경: {count}개',
  ),
  '同名台的默认路：{count} 台': (
    en: 'Default routes: {count}',
    ja: 'デフォルトルート設定: {count} 件',
    ko: '기본 경로 설정: {count}개',
  ),
  '界面与播放设置：{count} 项': (
    en: 'UI & playback settings: {count}',
    ja: 'UI・再生設定: {count} 項目',
    ko: '화면 및 재생 설정: {count}개',
  ),
  '全局请求头：{count} 条': (
    en: 'Global headers: {count}',
    ja: 'グローバルヘッダー: {count} 件',
    ko: '전역 헤더: {count}개',
  ),
  'PIN 是 4–6 位数字': (
    en: 'PIN must be 4–6 digits',
    ja: 'PIN は 4〜6 桁の数字です',
    ko: 'PIN은 4–6자리 숫자입니다',
  ),
  'PIN 不对，再试一次': (
    en: 'Incorrect PIN, try again',
    ja: 'PIN が違います。もう一度お試しください',
    ko: 'PIN이 올바르지 않습니다. 다시 시도하세요',
  ),
  'StreamTV 已锁定': (
    en: 'StreamTV is locked',
    ja: 'StreamTV はロックされています',
    ko: 'StreamTV가 잠겨 있습니다',
  ),
  '输入 4–6 位 PIN 继续': (
    en: 'Enter your 4–6 digit PIN to continue',
    ja: '続行するには 4〜6 桁の PIN を入力してください',
    ko: '계속하려면 4–6자리 PIN을 입력하세요',
  ),
  '解锁': (
    en: 'Unlock',
    ja: 'ロック解除',
    ko: '잠금 해제',
  ),
  'PIN 只保存在本机，配置备份里没有它。忘记 PIN 时只能清掉应用数据重来。': (
    en: 'PIN is stored locally only and excluded from config backups. If forgotten, clear app data to reset.',
    ja: 'PIN はこの端末のみに保存され、設定バックアップには含まれません。忘れた場合はアプリデータを消去してください。',
    ko: 'PIN은 이 기기에만 저장되며 설정 백업에 포함되지 않습니다. 잊어버린 경우 앱 데이터를 초기화해야 합니다.',
  ),
  '输入 PIN': (
    en: 'Enter PIN',
    ja: 'PIN を入力',
    ko: 'PIN 입력',
  ),
  'PIN 不对': (
    en: 'Incorrect PIN',
    ja: 'PIN が正しくありません',
    ko: 'PIN이 틀립니다',
  ),
  '取消': (
    en: 'Cancel',
    ja: 'キャンセル',
    ko: '취소',
  ),
  '确认': (
    en: 'Confirm',
    ja: '確認',
    ko: '확인',
  ),
  '设置应用锁 PIN': (
    en: 'Set App Lock PIN',
    ja: 'アプリロック PIN を設定',
    ko: '앱 잠금 PIN 설정',
  ),
  '两次输入不一致': (
    en: 'PINs do not match',
    ja: '2 回の入力が一致しません',
    ko: '두 번 입력한 PIN이 일치하지 않습니다',
  ),
  'PIN 只保存在本机，不会写进配置备份。忘记后只能清掉应用数据。': (
    en: 'PIN is stored locally only and not included in backups. If forgotten, clear app data.',
    ja: 'PIN はこの端末のみに保存され、バックアップに含まれません。忘れた場合はアプリデータを消去してください。',
    ko: 'PIN은 이 기기에만 저장되며 백업에 포함되지 않습니다. 잊어버리면 앱 데이터를 초기화해야 합니다.',
  ),
  '新 PIN（4–6 位数字）': (
    en: 'New PIN (4–6 digits)',
    ja: '新しい PIN（4〜6 桁）',
    ko: '새 PIN (4–6자리 숫자)',
  ),
  '再输一次': (
    en: 'Re-enter PIN',
    ja: 'もう一度入力',
    ko: '다시 입력',
  ),
  '保存': (
    en: 'Save',
    ja: '保存',
    ko: '저장',
  ),
  '原始响应已复制': (
    en: 'Raw response copied',
    ja: '生レスポンスをコピーしました',
    ko: '원본 응답이 복사되었습니다',
  ),
  '局域网渲染设备': (
    en: 'LAN Renderers',
    ja: 'LAN レンダラー機器',
    ko: 'LAN 렌더러 기기',
  ),
  '投屏失败': (
    en: 'Cast failed',
    ja: 'キャストに失敗しました',
    ko: '캐스트 실패',
  ),
  '投屏到电视': (
    en: 'Cast to TV',
    ja: 'テレビにキャスト',
    ko: 'TV로 캐스트',
  ),
  '关闭': (
    en: 'Close',
    ja: '閉じる',
    ko: '닫기',
  ),
  ' 等 {count} 项': (
    en: ' ({count} total)',
    ja: ' など {count} 件',
    ko: ' 등 {count}개',
  ),
  '这一路带有自定义请求头（{names}{suffix}）。DLNA 设备只会拿到地址，不会带上这些头；若电视黑屏或报错，请换一路免鉴权的源再投。': (
    en: 'This stream uses custom headers ({names}{suffix}). DLNA devices only receive the URL without headers; if the TV shows a black screen or error, try an unauthenticated source.',
    ja: 'このストリームにはカスタムヘッダー（{names}{suffix}）が含まれます。DLNA 機器には URL のみが渡されるため、映らない場合は認証不要のソースに切り替えてください。',
    ko: '이 스트림에는 사용자 지정 헤더({names}{suffix})가 있습니다. DLNA 기기는 헤더 없이 URL만 받으므로 화면이 나오지 않으면 인증이 필요 없는 소스로 변경하세요.',
  ),
  '正在投屏到 {name}': (
    en: 'Casting to {name}',
    ja: '{name} にキャスト中',
    ko: '{name}에 캐스트 중',
  ),
  '{host} · 本机已暂停播放': (
    en: '{host} · Local playback paused',
    ja: '{host} · ローカル再生を一時停止中',
    ko: '{host} · 로컬 재생 일시정지됨',
  ),
  '停止投屏': (
    en: 'Stop Casting',
    ja: 'キャスト停止',
    ko: '캐스트 중지',
  ),
  '重新搜索': (
    en: 'Rescan',
    ja: '再検索',
    ko: '다시 검색',
  ),
  '正在搜索 MediaRenderer（发出 M-SEARCH 后等 3 秒）…': (
    en: 'Searching for MediaRenderers (waiting 3s after M-SEARCH)…',
    ja: 'MediaRenderer を検索中（M-SEARCH 送信後 3 秒待機）…',
    ko: 'MediaRenderer 검색 중 (M-SEARCH 전송 후 3초 대기)…',
  ),
  '搜索失败：{error}': (
    en: 'Search failed: {error}',
    ja: '検索に失敗しました: {error}',
    ko: '검색 실패: {error}',
  ),
  '没有找到可投屏的设备。确认电视 / 盒子与本机在同一网段，并在电视上打开「投屏接收」或「DLNA 渲染器」后再刷新。': (
    en: 'No castable devices found. Ensure your TV/box is on the same network and DLNA / Cast receiver is enabled.',
    ja: 'キャスト可能な機器が見つかりませんでした。TV/ボックスが同じネットワークにあり、DLNA 受信が有効か確認してください。',
    ko: '캐스트할 기기를 찾지 못했습니다. TV/셋톱박스가 같은 네트워크에 있고 DLNA 수신이 켜져 있는지 확인하세요.',
  ),
  '不可投屏': (
    en: 'Unsupported',
    ja: 'キャスト不可',
    ko: '캐스트 불가',
  ),
  '收起原始报文': (
    en: 'Hide raw packet',
    ja: '生パケットを隠す',
    ko: '원본 패킷 숨기기',
  ),
  '原始发现与描述报文': (
    en: 'Raw discovery & description',
    ja: '検出・記述の生データ',
    ko: '원본 검색 및 설명 패킷',
  ),
  '投递成功 · {summary}': (
    en: 'Cast succeeded · {summary}',
    ja: '送信成功 · {summary}',
    ko: '전송 성공 · {summary}',
  ),
  '投递失败 · {detail}': (
    en: 'Cast failed · {detail}',
    ja: '送信失敗 · {detail}',
    ko: '전송 실패 · {detail}',
  ),
  '复制原始响应': (
    en: 'Copy raw response',
    ja: '生レスポンスをコピー',
    ko: '원본 응답 복사',
  ),
  'SSDP 发现 · 投屏后本机暂停播放，停止投屏时恢复': (
    en: 'SSDP discovery · Local playback pauses while casting and resumes on stop',
    ja: 'SSDP 検出 · キャスト中はローカル再生を一時停止し、停止時に再開します',
    ko: 'SSDP 검색 · 캐스트 중에는 로컬 재생이 일시정지되며 중지 시 재개됩니다',
  ),
  '已对这 {count} 台做完整理': (
    en: 'Updated {count} channels',
    ja: '{count} 件のチャンネルを整理しました',
    ko: '{count}개 채널을 정리했습니다',
  ),
  '已把这一路设为该台的默认来源': (
    en: 'Set as default source for this channel',
    ja: 'このルートを既定のソースに設定しました',
    ko: '이 경로를 해당 채널의 기본 소스로 설정했습니다',
  ),
  '搜索频道名或 tvg-id': (
    en: 'Search channel name or tvg-id',
    ja: 'チャンネル名または tvg-id で検索',
    ko: '채널 이름 또는 tvg-id 검색',
  ),
  '关闭实时预览': (
    en: 'Disable live preview',
    ja: 'ライブプレビューをオフ',
    ko: '실시간 미리보기 끄기',
  ),
  '开启实时预览': (
    en: 'Enable live preview',
    ja: 'ライブプレビューをオン',
    ko: '실시간 미리보기 켜기',
  ),
  '显示全部频道': (
    en: 'Show all channels',
    ja: 'すべてのチャンネルを表示',
    ko: '전체 채널 보기',
  ),
  '只看收藏': (
    en: 'Favorites only',
    ja: 'お気に入りのみ',
    ko: '즐겨찾기만 보기',
  ),
  '停止抽检': (
    en: 'Stop probing',
    ja: 'チェック停止',
    ko: '점검 중지',
  ),
  '抽检这些频道（最多 {cap} 路）': (
    en: 'Probe channels (up to {cap} streams)',
    ja: 'チャンネルを疎通チェック（最大 {cap} 件）',
    ko: '채널 연결 점검 (최대 {cap}개)',
  ),
  '退出整理': (
    en: 'Done',
    ja: '整理を終了',
    ko: '정리 완료',
  ),
  '整理：多选后批量收藏、隐藏、改分组': (
    en: 'Manage: batch favorite, hide, or move groups',
    ja: '整理: 複数選択でお気に入り・非表示・グループ変更',
    ko: '정리: 일괄 즐겨찾기, 숨기기, 그룹 이동',
  ),
  '直播': (
    en: 'LIVE',
    ja: 'ライブ',
    ko: 'LIVE',
  ),
  '可回看': (
    en: 'Catchup',
    ja: '見逃し',
    ko: '다시보기',
  ),
  '订阅里的地址\n{old}\n\n现在按这条播\n{fixed}': (
    en: 'Playlist URL\n{old}\n\nPlaying override\n{fixed}',
    ja: 'プレイリスト URL\n{old}\n\n現在の再生 URL\n{fixed}',
    ko: '재생목록 주소\n{old}\n\n현재 재생 주소\n{fixed}',
  ),
  '已改地址': (
    en: 'URL Edited',
    ja: 'URL 変更済',
    ko: '주소 변경됨',
  ),
  '取消收藏': (
    en: 'Unfavorite',
    ja: 'お気に入り解除',
    ko: '즐겨찾기 해제',
  ),
  '收藏': (
    en: 'Favorite',
    ja: 'お気に入り',
    ko: '즐겨찾기',
  ),
  '抽检通过：拿到 {bytes} 字节': (
    en: 'Probe OK: received {bytes} bytes',
    ja: 'チェック成功: {bytes} バイト受信',
    ko: '점검 통과: {bytes}바이트 수신',
  ),
  '{err}（播放器对着这种地址只会一直缓冲）': (
    en: '{err} (player will buffer indefinitely)',
    ja: '{err}（プレーヤーは延々とバッファリングします）',
    ko: '{err} (재생기가 계속 버퍼링만 하게 됩니다)',
  ),
  '连上了但一直没数据': (
    en: 'Connected but no data received',
    ja: '接続しましたがデータがありません',
    ko: '연결되었으나 데이터가 없습니다',
  ),
  '只收到 TS 空包': (
    en: 'Received only null TS packets',
    ja: 'TS 空パケットのみ受信しました',
    ko: 'TS 빈 패킷만 수신되었습니다',
  ),
  '连不上': (
    en: 'Unreachable',
    ja: '接続できません',
    ko: '연결할 수 없음',
  ),
  '连接成功但没有数据': (
    en: 'Connected but empty response',
    ja: '接続成功・データなし',
    ko: '연결 성공했으나 데이터 없음',
  ),
  '不出数据': (
    en: 'No Data',
    ja: 'データなし',
    ko: '데이터 없음',
  ),
  '不出画面': (
    en: 'No Video',
    ja: '映像なし',
    ko: '화면 없음',
  ),
  '抽检不通': (
    en: 'Unreachable',
    ja: '疎通不可',
    ko: '연결 불가',
  ),
  '{count} 路': (
    en: '{count} routes',
    ja: '{count} 系統',
    ko: '{count}개 경로',
  ),
  '{name} · {count} 路来源': (
    en: '{name} · {count} sources',
    ja: '{name} · {count} ソース',
    ko: '{name} · {count}개 소스',
  ),
  '标「默认」的是你设为默认的那一路。整行点一下这次就播它；「设为默认」改的是以后每次走哪一路。': (
    en: 'The route marked "Default" is your preferred choice. Tap a row to play it now, or "Set Default" for future playback.',
    ja: '「既定」はあなたが設定したルートです。行をタップすると今回再生し、「既定に設定」で次回以降の既定になります。',
    ko: '"기본" 표시는 사용자가 지정한 기본 경로입니다. 행을 누르면 이번에 바로 재생하고, "기본으로 설정"은 이후 기본 경로를 바꿉니다.',
  ),
  '标「默认」的是程序排在最前的那一路：有抽检结论时挑通过的，还没检测过就按订阅顺序。整行点一下这次就播它；「设为默认」改的是以后每次走哪一路。': (
    en: 'The route marked "Default" is auto-selected (verified working first, otherwise playlist order). Tap a row to play now, or "Set Default".',
    ja: '「既定」は自動選択された最優先ルートです（疎通確認済みを優先、未確認は登録順）。行をタップして再生するか「既定に設定」で固定できます。',
    ko: '"기본" 표시는 자동 선택된 최우선 경로입니다(점검 통과 우선, 미점검은 목록 순). 행을 눌러 바로 재생하거나 "기본으로 설정"할 수 있습니다.',
  ),
  '取消默认，改自动挑路': (
    en: 'Clear default (auto-select)',
    ja: '既定を解除して自動選択に戻す',
    ko: '기본 해제 후 자동 선택',
  ),
  '未分组': (
    en: 'Ungrouped',
    ja: '未分類',
    ko: '미분류',
  ),
  '默认': (
    en: 'Default',
    ja: '既定',
    ko: '기본',
  ),
  '抽检通过': (
    en: 'OK',
    ja: '疎通 OK',
    ko: '점검 통과',
  ),
  '播这一路': (
    en: 'Play this',
    ja: 'これを再生',
    ko: '이 경로 재생',
  ),
  '设为默认': (
    en: 'Set Default',
    ja: '既定に設定',
    ko: '기본으로 설정',
  ),
  '流地址已复制到剪贴板': (
    en: 'Stream URL copied to clipboard',
    ja: 'ストリーム URL をコピーしました',
    ko: '스트림 주소가 클립보드에 복사되었습니다',
  ),
  '已恢复成订阅里给的原地址': (
    en: 'Restored original playlist URL',
    ja: 'プレイリストの元の URL に戻しました',
    ko: '재생목록의 원래 주소로 복원했습니다',
  ),
  '其他启用的源里没有和这台同名的地址，可以改用「手动改播放地址」': (
    en: 'No matching channel name in other enabled sources; use "Edit Stream URL" instead',
    ja: '他の有効なソースに同名チャンネルがありません。「URL を手動変更」をご利用ください',
    ko: '다른 활성화된 소스에 같은 이름의 채널이 없습니다. "재생 주소 수동 변경"을 사용하세요',
  ),
  '改用其他源里「{name}」的地址': (
    en: 'Use "{name}" from another source',
    ja: '他ソースの「{name}」を使用',
    ko: '다른 소스의 "{name}" 주소 사용',
  ),
  '现在这条：{url}\n\n下面 {count} 条是其他源里的同名台，选一条以后就固定按它播。': (
    en: 'Current: {url}\n\nBelow are {count} matching streams from other sources. Pick one to pin it.',
    ja: '現在: {url}\n\n以下 {count} 件の他ソース同名チャンネルから選択して固定できます。',
    ko: '현재 주소: {url}\n\n아래 {count}개의 다른 소스 동일 채널 중 하나를 선택하면 고정 재생됩니다.',
  ),
  '另一个源': (
    en: 'Another source',
    ja: '別のソース',
    ko: '다른 소스',
  ),
  '这台已改播「{name}」的地址': (
    en: 'Switched to URL from "{name}"',
    ja: '「{name}」の URL に変更しました',
    ko: '"{name}"의 주소로 변경했습니다',
  ),
  '改「{name}」的播放地址': (
    en: 'Edit Stream URL for "{name}"',
    ja: '「{name}」の再生 URL を変更',
    ko: '"{name}" 재생 주소 변경',
  ),
  '播放地址': (
    en: 'Stream URL',
    ja: 'ストリーム URL',
    ko: '재생 주소',
  ),
  '订阅里的原地址：{url}': (
    en: 'Original playlist URL: {url}',
    ja: '元の URL: {url}',
    ko: '원래 재생목록 주소: {url}',
  ),
  '地址不能为空；要恢复原地址请用菜单里的「恢复订阅里的原地址」': (
    en: 'URL cannot be empty; use "Restore Original URL" from the menu to reset',
    ja: 'URL は空にできません。元に戻すにはメニューの「元の URL に戻す」を使用してください',
    ko: '주소는 비워 둘 수 없습니다. 복원하려면 메뉴에서 "원래 주소 복원"을 사용하세요',
  ),
  '地址要带协议，比如 http:// 或 https://': (
    en: 'URL must include a scheme such as http:// or https://',
    ja: 'http:// や https:// などのスキームを含めてください',
    ko: 'http:// 또는 https:// 같은 프로토콜을 포함해야 합니다',
  ),
  '已改地址：这一台以后按新地址播，抽检也探新地址': (
    en: 'URL updated for playback and probing',
    ja: 'URL を更新しました（再生・チェックとも新 URL を使用）',
    ko: '주소가 변경되었습니다 (재생 및 점검 시 새 주소 사용)',
  ),
  '更多': (
    en: 'More',
    ja: 'その他',
    ko: '더보기',
  ),
  '播放': (
    en: 'Play',
    ja: '再生',
    ko: '재생',
  ),
  '央视频官方直播': (
    en: 'CCTV Official Live',
    ja: 'CCTV 公式ライブ',
    ko: 'CCTV 공식 라이브',
  ),
  '节目单': (
    en: 'Guide',
    ja: '番組表',
    ko: '편성표',
  ),
  '节目单（这台没匹配）': (
    en: 'Guide (no EPG match)',
    ja: '番組表（EPG 未一致）',
    ko: '편성표 (매칭 없음)',
  ),
  '复制流地址': (
    en: 'Copy Stream URL',
    ja: 'URL をコピー',
    ko: '스트림 주소 복사',
  ),
  '改用其他源的地址': (
    en: 'Use URL from Other Source',
    ja: '他ソースの URL を使用',
    ko: '다른 소스의 주소 사용',
  ),
  '手动改播放地址': (
    en: 'Edit Stream URL',
    ja: '再生 URL を手動変更',
    ko: '재생 주소 수동 변경',
  ),
  '再改一次播放地址': (
    en: 'Edit Stream URL Again',
    ja: '再生 URL を再変更',
    ko: '재생 주소 다시 변경',
  ),
  '恢复订阅里的原地址': (
    en: 'Restore Original URL',
    ja: '元の URL に戻す',
    ko: '원래 주소 복원',
  ),
  '已选 {count} 台': (
    en: '{count} selected',
    ja: '{count} 件選択',
    ko: '{count}개 선택됨',
  ),
  '全选本页': (
    en: 'Select All',
    ja: 'すべて選択',
    ko: '모두 선택',
  ),
  '清空': (
    en: 'Clear',
    ja: 'クリア',
    ko: '지우기',
  ),
  '隐藏': (
    en: 'Hide',
    ja: '非表示',
    ko: '숨기기',
  ),
  '移到分组': (
    en: 'Move to Group',
    ja: 'グループへ移動',
    ko: '그룹으로 이동',
  ),
  '移出分组': (
    en: 'Reset Group',
    ja: 'グループを戻す',
    ko: '그룹에서 빼기',
  ),
  '分组改名与排序': (
    en: 'Rename & Sort Groups',
    ja: 'グループ名変更・並び替え',
    ko: '그룹 이름 변경 및 정렬',
  ),
  '已改播 {url}': (
    en: 'Override: {url}',
    ja: '変更済: {url}',
    ko: '변경된 주소: {url}',
  ),
  '{count} 路来源 · 直播中': (
    en: '{count} sources · Live',
    ja: '{count} ソース · ライブ中',
    ko: '{count}개 소스 · 방송 중',
  ),
  '缺台标 {missing} 个 · 共 {total} 台': (
    en: '{missing} missing logos · {total} total',
    ja: 'ロゴなし {missing} 件 · 計 {total} チャンネル',
    ko: '로고 없음 {missing}개 · 총 {total}개',
  ),
  '已隐藏 {hidden} 个': (
    en: '{hidden} hidden',
    ja: '{hidden} 件非表示',
    ko: '{hidden}개 숨김',
  ),
  '取消筛选': (
    en: 'Clear Filter',
    ja: 'フィルタ解除',
    ko: '필터 해제',
  ),
  '点一个已有分组，或在下面填一个新名字。': (
    en: 'Pick an existing group or enter a new name below.',
    ja: '既存のグループを選ぶか、下に新しい名前を入力してください。',
    ko: '기존 그룹을 선택하거나 아래에 새 이름을 입력하세요.',
  ),
  '新建分组名': (
    en: 'New group name',
    ja: '新しいグループ名',
    ko: '새 그룹 이름',
  ),
  '移过去': (
    en: 'Move',
    ja: '移動',
    ko: '이동',
  ),
  '分组显示名': (
    en: 'Group Display Name',
    ja: 'グループ表示名',
    ko: '그룹 표시 이름',
  ),
  '订阅里这一组叫「{group}」。改的只是这里的显示名，刷新订阅不会把改好的名字冲掉。': (
    en: 'Original group name: "{group}". Only the display name changes and survives playlist refreshes.',
    ja: '元のグループ名は「{group}」です。表示名のみ変更され、ソース更新後も保持されます。',
    ko: '원래 그룹 이름은 "{group}"입니다. 표시 이름만 바뀌며 소스 새로고침 시에도 유지됩니다.',
  ),
  '显示为': (
    en: 'Display as',
    ja: '表示名',
    ko: '표시 이름',
  ),
  '恢复原名': (
    en: 'Restore Original',
    ja: '元の名前に戻す',
    ko: '원래 이름 복원',
  ),
  '确定': (
    en: 'OK',
    ja: 'OK',
    ko: '확인',
  ),
  '这些订阅里还没有分组。': (
    en: 'No groups in these sources yet.',
    ja: 'これらのソースにはまだグループがありません。',
    ko: '이 소스에는 아직 그룹이 없습니다.',
  ),
  '原名 {group}': (
    en: 'Original: {group}',
    ja: '元の名前: {group}',
    ko: '원래 이름: {group}',
  ),
  '改名': (
    en: 'Rename',
    ja: '名前変更',
    ko: '이름 변경',
  ),
  '保存顺序': (
    en: 'Save Order',
    ja: '並び順を保存',
    ko: '순서 저장',
  ),
  '全部组一起看：一个台名一行，点「几路」选播哪一路。': (
    en: 'All groups merged: one row per channel name; tap route badge to switch.',
    ja: '全グループ統合: 同名チャンネルを 1 行にまとめ、バッジから系統を選択できます。',
    ko: '전체 그룹 통합: 같은 이름 채널을 한 줄로 묶고 경로 배지를 눌러 전환합니다.',
  ),
  '同一个台名出现在多个源里时，按源看得最准。': (
    en: 'View by source when the same channel appears across multiple playlists.',
    ja: '複数のソースに同名チャンネルがある場合はソース別表示が便利です。',
    ko: '여러 소스에 같은 채널이 있을 때는 소스별로 보는 것이 정확합니다.',
  ),
  '按 tvg-group 归类；组内同名台并成一行，点「几路」选播哪一路。': (
    en: 'Grouped by tvg-group; same-name channels merged per group.',
    ja: 'tvg-group ごとに分類し、グループ内の同名チャンネルを統合表示します。',
    ko: 'tvg-group별로 분류하고 그룹 내 동일 이름 채널을 한 줄로 묶습니다.',
  ),
  '一个台名一行，点「几路」选播哪一路。': (
    en: 'One row per channel; tap route badge to pick source.',
    ja: '1 チャンネル 1 行で表示。バッジから系統を選択できます。',
    ko: '채널명당 한 줄로 표시하며 경로 배지로 소스를 선택합니다.',
  ),
  '同名台出现在多个源里时，按源看得最准。': (
    en: 'Best for browsing channels by individual source.',
    ja: 'ソースごとのチャンネル構成を確認するのに適しています。',
    ko: '여러 소스에 같은 채널이 있을 때 소스별로 보기 좋습니다.',
  ),
  '按 tvg-group 归类，组内同名台并成一行。': (
    en: 'Grouped by tvg-group with same-name channels merged.',
    ja: 'tvg-group で分類し、同名チャンネルを統合します。',
    ko: 'tvg-group별 분류 및 동일 채널 통합.',
  ),
  '按分组': (
    en: 'Groups',
    ja: 'グループ',
    ko: '그룹별',
  ),
  '按订阅源': (
    en: 'Sources',
    ja: 'ソース別',
    ko: '소스별',
  ),
  '同名合并': (
    en: 'Merged',
    ja: '統合',
    ko: '이름 통합',
  ),
  '全部源': (
    en: 'All Sources',
    ja: 'すべてのソース',
    ko: '모든 소스',
  ),
  '全部分组': (
    en: 'All Groups',
    ja: 'すべてのグループ',
    ko: '모든 그룹',
  ),
  '当前筛选下没有频道': (
    en: 'No channels match the current filter',
    ja: '現在の条件に一致するチャンネルがありません',
    ko: '현재 필터에 맞는 채널이 없습니다',
  ),
  '去「源」页添加并刷新': (
    en: 'Add & Refresh in Sources',
    ja: '「ソース」で追加・更新',
    ko: '"소스" 탭에서 추가 및 새로고침',
  ),
  '现在没有可导出的配置：先添加订阅，或在设置里改动点什么。': (
    en: 'Nothing to export yet: add a source or change a setting first.',
    ja: 'エクスポートする設定がありません。先にソースを追加するか設定を変更してください。',
    ko: '내보낼 설정이 없습니다. 먼저 소스를 추가하거나 설정을 변경하세요.',
  ),
  '没写出去：取消了这个动作': (
    en: 'Export cancelled',
    ja: 'エクスポートをキャンセルしました',
    ko: '내보내기가 취소되었습니다',
  ),
  '已导出 {path}\n{desc}{suffix}': (
    en: 'Exported {path}\n{desc}{suffix}',
    ja: 'エクスポート完了 {path}\n{desc}{suffix}',
    ko: '내보내기 완료 {path}\n{desc}{suffix}',
  ),
  '（不含请求头）': (
    en: ' (without headers)',
    ja: '（ヘッダー除外）',
    ko: ' (헤더 제외)',
  ),
  '导出失败：{error}': (
    en: 'Export failed: {error}',
    ja: 'エクスポート失敗: {error}',
    ko: '내보내기 실패: {error}',
  ),
  '把配置保存为': (
    en: 'Save Config As',
    ja: '設定を名前を付けて保存',
    ko: '설정을 다른 이름으로 저장',
  ),
  '选择要导入的配置': (
    en: 'Select Config to Import',
    ja: 'インポートする設定を選択',
    ko: '가져올 설정 파일 선택',
  ),
  '这份备份里没有能导入的内容。': (
    en: 'No importable content found in this backup.',
    ja: 'このバックアップにはインポート可能な内容がありません。',
    ko: '이 백업에 가져올 수 있는 내용이 없습니다.',
  ),
  '导入完成\n{lines}{tail}': (
    en: 'Import complete\n{lines}{tail}',
    ja: 'インポート完了\n{lines}{tail}',
    ko: '가져오기 완료\n{lines}{tail}',
  ),
  '\n订阅与节目单已刷新': (
    en: '\nSources and EPG refreshed',
    ja: '\nソースと番組表を更新しました',
    ko: '\n소스와 편성표를 새로고침했습니다',
  ),
  '\n到「源」页刷新订阅后才会出现频道': (
    en: '\nRefresh sources in the Sources tab to load channels',
    ja: '\n「ソース」タブで更新するとチャンネルが表示されます',
    ko: '\n"소스" 탭에서 새로고침하면 채널이 표시됩니다',
  ),
  '导入失败：{error}': (
    en: 'Import failed: {error}',
    ja: 'インポート失敗: {error}',
    ko: '가져오기 실패: {error}',
  ),
  '导入这份配置': (
    en: 'Import This Config',
    ja: 'この設定をインポート',
    ko: '이 설정 가져오기',
  ),
  '导出于 {time}': (
    en: 'Exported at {time}',
    ja: 'エクスポート日時: {time}',
    ko: '내보낸 시간: {time}',
  ),
  '只新增和更新，不会删掉本机现有的订阅。': (
    en: 'Only adds and updates; existing local sources will not be deleted.',
    ja: '追加と更新のみ行い、既存のローカルソースは削除されません。',
    ko: '추가 및 업데이트만 수행하며 기존 로컬 소스는 삭제되지 않습니다.',
  ),
  '文件里有 {count} 处名字像登录凭证的请求头（Cookie、Authorization 之类）。带上才能直接播，但这份文件就等于凭证，别放到公开网盘或群里。': (
    en: 'This file contains {count} credential-like headers (Cookie, Authorization, etc.). Keep it private and do not share publicly.',
    ja: 'ファイル内にログイン情報らしいヘッダー（Cookie、Authorization など）が {count} 件含まれています。公開の場に共有しないでください。',
    ko: '파일에 로그인 자격 증명과 유사한 헤더(Cookie, Authorization 등)가 {count}개 있습니다. 공개 장소에 공유하지 마세요.',
  ),
  '带上文件里的请求头': (
    en: 'Include headers from file',
    ja: 'ファイル内のヘッダーを含める',
    ko: '파일의 헤더 포함',
  ),
  '导入后刷新订阅与节目单': (
    en: 'Refresh sources & EPG after import',
    ja: 'インポート後にソースと番組表を更新',
    ko: '가져온 후 소스 및 편성표 새로고침',
  ),
  '逐个订阅拉一次列表并抓节目单，源多时要等一会儿': (
    en: 'Fetches playlists and EPG for each source; may take a moment',
    ja: '各ソースのリストと番組表を順番に取得します（ソースが多い場合は少し時間がかかります）',
    ko: '각 소스의 목록과 편성표를 가져옵니다 (소스가 많으면 시간이 걸릴 수 있습니다)',
  ),
  '导入': (
    en: 'Import',
    ja: 'インポート',
    ko: '가져오기',
  ),
  '导出配置': (
    en: 'Export Config',
    ja: '設定をエクスポート',
    ko: '설정 내보내기',
  ),
  '导入配置': (
    en: 'Import Config',
    ja: '設定をインポート',
    ko: '설정 가져오기',
  ),
  '带上请求头': (
    en: 'Include Headers',
    ja: 'ヘッダーを含める',
    ko: '헤더 포함',
  ),
  '当前配置里没有 Cookie / Authorization 这类凭证头。': (
    en: 'No Cookie / Authorization credential headers in current config.',
    ja: '現在の設定に Cookie / Authorization などの認証ヘッダーはありません。',
    ko: '현재 설정에 Cookie / Authorization 같은 자격 증명 헤더가 없습니다.',
  ),
  '本机有 {count} 处凭证头，导出就等于把登录凭证写进文件；不带则新机要自己重填 UA 与 Cookie。': (
    en: '{count} credential headers found locally. Exporting includes them in the file; excluding means re-entering UA/Cookie on a new device.',
    ja: 'ローカルに {count} 件の認証ヘッダーがあります。含めない場合、新しい端末で UA や Cookie を再入力する必要があります。',
    ko: '로컬에 {count}개의 자격 증명 헤더가 있습니다. 제외하면 새 기기에서 UA와 Cookie를 다시 입력해야 합니다.',
  ),
  '导完立刻拉一遍列表，新机不用再去「源」页逐个点': (
    en: 'Automatically fetches playlists right after import',
    ja: 'インポート直後にリストを自動取得します',
    ko: '가져오기 직후 목록을 자동으로 불러옵니다',
  ),
  '备份里是：订阅地址与开关、节目单地址、脚本服务的路径与端口、手动改好的播放地址、收藏、隐藏的台、分组改名与顺序、单台改的分组、外观与播放设置。频道表、节目单正文、录像和本地文件库不进备份。': (
    en: 'Includes: source URLs & toggles, EPG URLs, script services, custom stream URLs, favorites, hidden channels, group renames/order, appearance & playback settings. Channel cache and EPG data are excluded.',
    ja: '含まれる内容: ソース URL・状態、EPG URL、スクリプト設定、手動変更 URL、お気に入り、非表示、グループ設定、外観・再生設定。チャンネルキャッシュや番組表データは含まれません。',
    ko: '포함 항목: 소스 주소 및 상태, 편성표 주소, 스크립트 서비스, 수동 변경 주소, 즐겨찾기, 숨긴 채널, 그룹 설정, 화면 및 재생 설정. 채널 캐시와 편성표 본문은 제외됩니다.',
  ),
  '没有可续播的进度': (
    en: 'No resume position',
    ja: '再開位置なし',
    ko: '이어보기 기록 없음',
  ),
  '播到 {played}': (
    en: 'Played {played}',
    ja: '再生位置 {played}',
    ko: '{played}까지 재생',
  ),
  '播到 {played} / {total}': (
    en: 'Played {played} / {total}',
    ja: '再生位置 {played} / {total}',
    ko: '{played} / {total} 재생',
  ),
  '今天': (
    en: 'Today',
    ja: '今日',
    ko: '오늘',
  ),
  '昨天': (
    en: 'Yesterday',
    ja: '昨日',
    ko: '어제',
  ),
  '前天': (
    en: '2 days ago',
    ja: '一昨日',
    ko: '그저께',
  ),
  '{month}月{day}日': (
    en: '{month}/{day}',
    ja: '{month}月{day}日',
    ko: '{month}월 {day}일',
  ),
  '{year}年{text}': (
    en: '{text}/{year}',
    ja: '{year}年{text}',
    ko: '{year}년 {text}',
  ),
  '加为订阅源并起播': (
    en: 'Add as source and play',
    ja: 'ソースに追加して再生',
    ko: '소스로 추가하고 재생',
  ),
  '频道': (
    en: 'Channel',
    ja: 'チャンネル',
    ko: '채널',
  ),
  '看过 {count} 次': (
    en: 'Watched {count}×',
    ja: '{count} 回視聴',
    ko: '{count}회 시청',
  ),
  '搜索频道、文件与记录': (
    en: 'Search channels, files & history',
    ja: 'チャンネル・ファイル・履歴を検索',
    ko: '채널, 파일 및 기록 검색',
  ),
  '没有匹配的频道、地址或记录': (
    en: 'No matching channels, URLs, or history',
    ja: '一致するチャンネル・URL・履歴はありません',
    ko: '일치하는 채널, 주소 또는 기록이 없습니다',
  ),
  '还没有可用的节目单：先在「源」页刷新列表，再抓取 EPG。': (
    en: 'No EPG available yet: refresh playlists in Sources, then fetch EPG.',
    ja: '利用可能な番組表がありません。「ソース」でリストを更新してから EPG を取得してください。',
    ko: '사용 가능한 편성표가 없습니다. 먼저 "소스"에서 목록을 새로고침한 뒤 EPG를 가져오세요.',
  ),
  '{count} 台可选': (
    en: '{count} ch',
    ja: '{count} 局',
    ko: '{count}개 채널',
  ),
  '搜频道（{count} 台）': (
    en: 'Search channels ({count})',
    ja: 'チャンネル検索（{count} 局）',
    ko: '채널 검색 ({count}개)',
  ),
  '没有匹配「{query}」的频道': (
    en: 'No channels matching "{query}"',
    ja: '「{query}」に一致するチャンネルがありません',
    ko: '"{query}"와 일치하는 채널이 없습니다',
  ),
  '切换为单台列表': (
    en: 'Switch to single-channel list',
    ja: '単一チャンネルリストに切替',
    ko: '단일 채널 목록으로 전환',
  ),
  '切换为 TiviMate 时间轴': (
    en: 'Switch to TiviMate timeline',
    ja: 'TiviMate タイムラインに切替',
    ko: 'TiviMate 타임라인으로 전환',
  ),
  '重新抓取节目单': (
    en: 'Refresh EPG',
    ja: '番組表を再取得',
    ko: '편성표 새로고침',
  ),
  '昨天 {label}': (
    en: 'Yesterday {label}',
    ja: '昨日 {label}',
    ko: '어제 {label}',
  ),
  '今天 {label}': (
    en: 'Today {label}',
    ja: '今日 {label}',
    ko: '오늘 {label}',
  ),
  '明天 {label}': (
    en: 'Tomorrow {label}',
    ja: '明日 {label}',
    ko: '내일 {label}',
  ),
  '{name} 当天没有节目数据': (
    en: 'No programme data for {name} on this day',
    ja: '{name} のこの日の番組データはありません',
    ko: '이 날짜에 {name}의 프로그램 데이터가 없습니다',
  ),
  '直播中': (
    en: 'Live',
    ja: '放送中',
    ko: '방송 중',
  ),
  '进行中': (
    en: 'On Air',
    ja: '放送中',
    ko: '방영 중',
  ),
  '回看': (
    en: 'Catchup',
    ja: '見逃し',
    ko: '다시보기',
  ),
  '筛选节目单频道 ({count})': (
    en: 'Filter guide channels ({count})',
    ja: '番組表チャンネルを絞り込む ({count})',
    ko: '편성표 채널 필터 ({count})',
  ),
  '此刻': (
    en: 'Now',
    ja: '現在',
    ko: '지금',
  ),
  '清空播放记录': (
    en: 'Clear Watch History',
    ja: '視聴履歴を消去',
    ko: '시청 기록 지우기',
  ),
  '清空后「继续观看」和自动续播的起点都会没了，源和频道本身不受影响。': (
    en: 'Clearing removes "Continue Watching" and resume points. Sources and channels are unaffected.',
    ja: '消去すると「視聴を続ける」と再開位置がリセットされます。ソースやチャンネルには影響しません。',
    ko: '지우면 "이어보기" 및 자동 이어보기 위치가 삭제됩니다. 소스와 채널은 유지됩니다.',
  ),
  '按名称筛选记录': (
    en: 'Filter history by name',
    ja: '名前で履歴を絞り込む',
    ko: '이름으로 기록 필터링',
  ),
  '显示全部记录': (
    en: 'Show all history',
    ja: 'すべての履歴を表示',
    ko: '전체 기록 보기',
  ),
  '只看能续播的': (
    en: 'Resumable only',
    ja: '再開可能なもののみ',
    ko: '이어보기 가능만 보기',
  ),
  '还没有播放记录，播过的频道和文件会按天列在这里。': (
    en: 'No watch history yet. Played channels and files will appear here by day.',
    ja: '視聴履歴はまだありません。再生したチャンネルやファイルが日別で表示されます。',
    ko: '시청 기록이 아직 없습니다. 재생한 채널과 파일이 날짜별로 표시됩니다.',
  ),
  '当前筛选下没有记录': (
    en: 'No history matches filter',
    ja: '条件に一致する履歴はありません',
    ko: '현재 필터에 맞는 기록이 없습니다',
  ),
  '更多操作': (
    en: 'More actions',
    ja: 'その他の操作',
    ko: '더보기',
  ),
  '接着上次播': (
    en: 'Resume playback',
    ja: '続きから再生',
    ko: '이어서 재생',
  ),
  '删除这条记录': (
    en: 'Delete this entry',
    ja: 'この履歴を削除',
    ko: '이 기록 삭제',
  ),
  '媒体库已就绪': (
    en: 'Library Ready',
    ja: 'ライブラリ準備完了',
    ko: '라이브러리 준비 완료',
  ),
  '欢迎使用 StreamTV': (
    en: 'Welcome to StreamTV',
    ja: 'StreamTV へようこそ',
    ko: 'StreamTV에 오신 것을 환영합니다',
  ),
  '准备就绪 · {count} 个直播频道': (
    en: 'Ready · {count} Live Channels',
    ja: '準備完了 · {count} ライブチャンネル',
    ko: '준비 완료 · {count}개 실시간 채널',
  ),
  '打造你的跨平台专属电视中心': (
    en: 'Your Cross-Platform TV Hub',
    ja: 'クロスプラットフォーム TV センター',
    ko: '나만의 크로스 플랫폼 TV 센터',
  ),
  '支持 M3U/IPTV 订阅、XMLTV 节目单、7 天回看、多路自动换源与 DLNA 投屏。': (
    en: 'Supports M3U/IPTV playlists, XMLTV EPG, 7-day catchup, multi-route failover & DLNA casting.',
    ja: 'M3U/IPTV ソース、XMLTV 番組表、7 日間見逃し再生、自動フェイルオーバー、DLNA キャストに対応。',
    ko: 'M3U/IPTV 구독, XMLTV 편성표, 7일 다시보기, 다중 경로 자동 전환 및 DLNA 캐스트 지원.',
  ),
  '先添加 M3U 订阅地址、扫描二维码或接入 GitHub 仓库源，即刻开启高清直播体验。': (
    en: 'Add an M3U playlist URL, scan a QR code, or import from GitHub to start watching HD live TV.',
    ja: 'M3U URL の追加、QR コードの読み取り、または GitHub リポジトリから取り込んで視聴を始めましょう。',
    ko: 'M3U 주소를 추가하거나 QR 코드를 스캔하거나 GitHub 저장소 소스를 연결해 고화질 생방송을 시작하세요.',
  ),
  '立即播放': (
    en: 'Play Now',
    ja: '今すぐ再生',
    ko: '지금 재생',
  ),
  '添加订阅源': (
    en: 'Add Source',
    ja: 'ソースを追加',
    ko: '소스 추가',
  ),
  '浏览频道墙': (
    en: 'Browse Channels',
    ja: 'チャンネル一覧',
    ko: '채널 둘러보기',
  ),
  '点播': (
    en: 'VOD',
    ja: 'VOD',
    ko: 'VOD',
  ),
  '正在播：{title}': (
    en: 'Now playing: {title}',
    ja: '再生中: {title}',
    ko: '재생 중: {title}',
  ),
  '实时流媒体播放中': (
    en: 'Live stream playing',
    ja: 'ライブストリーム再生中',
    ko: '실시간 스트리밍 재생 중',
  ),
  '暂停': (
    en: 'Pause',
    ja: '一時停止',
    ko: '일시정지',
  ),
  '继续': (
    en: 'Resume',
    ja: '再開',
    ko: '계속 재생',
  ),
  '停止播放': (
    en: 'Stop',
    ja: '再生停止',
    ko: '재생 중지',
  ),
  '全屏观看': (
    en: 'Fullscreen',
    ja: '全画面表示',
    ko: '전체 화면',
  ),
  '我的收藏': (
    en: 'My Favorites',
    ja: 'お気に入り',
    ko: '내 즐겨찾기',
  ),
  '快速选台': (
    en: 'Quick Zap',
    ja: 'クイック選局',
    ko: '빠른 채널 선택',
  ),
  '全部频道': (
    en: 'All Channels',
    ja: 'すべてのチャンネル',
    ko: '전체 채널',
  ),
  '直播频道': (
    en: 'Live Channel',
    ja: 'ライブチャンネル',
    ko: '실시간 채널',
  ),
  '最近观看': (
    en: 'Recently Watched',
    ja: '最近視聴した項目',
    ko: '최근 시청',
  ),
  '查看全部': (
    en: 'View All',
    ja: 'すべて表示',
    ko: '모두 보기',
  ),
  '播过的频道、回看或点播内容会出现在这里，点一下接着上次位置继续。': (
    en: 'Watched channels, catchup, and VOD items appear here. Tap to resume.',
    ja: '視聴したチャンネル、見逃し、VOD がここに表示されます。タップで続きを再生します。',
    ko: '시청한 채널, 다시보기 또는 VOD가 여기에 표시됩니다. 누르면 이어서 재생됩니다.',
  ),
  '去挑一台': (
    en: 'Browse Channels',
    ja: 'チャンネルを選ぶ',
    ko: '채널 고르기',
  ),
  '全部播放记录': (
    en: 'All Watch History',
    ja: 'すべての視聴履歴',
    ko: '전체 시청 기록',
  ),
  '订阅源': (
    en: 'Sources',
    ja: 'ソース',
    ko: '소스',
  ),
  '播放记录': (
    en: 'History',
    ja: '視聴履歴',
    ko: '시청 기록',
  ),
  '媒体库概览': (
    en: 'Library Overview',
    ja: 'ライブラリ概要',
    ko: '라이브러리 개요',
  ),
  '常用动作': (
    en: 'Quick Actions',
    ja: 'クイック操作',
    ko: '빠른 작업',
  ),
  '节目单更新于 {time}': (
    en: 'EPG updated at {time}',
    ja: '番組表更新: {time}',
    ko: '편성표 업데이트: {time}',
  ),
  '刷新全部源': (
    en: 'Refresh All Sources',
    ja: '全ソースを更新',
    ko: '모든 소스 새로고침',
  ),
  '抓取节目单': (
    en: 'Fetch EPG',
    ja: '番組表を取得',
    ko: '편성표 가져오기',
  ),
  '设置': (
    en: 'Settings',
    ja: '設定',
    ko: '설정',
  ),
  '选择含订阅信息的图片': (
    en: 'Select image with playlist info',
    ja: 'ソース情報を含む画像を選択',
    ko: '소스 정보가 포함된 이미지 선택',
  ),
  '选择列表或脚本文件': (
    en: 'Select playlist or script file',
    ja: 'リストまたはスクリプトファイルを選択',
    ko: '재생목록 또는 스크립트 파일 선택',
  ),
  '二维码': (
    en: 'QR Code',
    ja: 'QR コード',
    ko: 'QR 코드',
  ),
  '二维码读到的内容里没有地址或请求头：\n{text}': (
    en: 'No URL or headers found in QR code:\n{text}',
    ja: 'QR コード内に URL やヘッダーが見つかりません:\n{text}',
    ko: 'QR 코드 내용에 주소나 헤더가 없습니다:\n{text}',
  ),
  '图里没有二维码。手机上不能识别图片文字，请在电脑端重试，或直接把地址粘贴进来。': (
    en: 'No QR code found. OCR is not available on mobile; retry on desktop or paste the URL directly.',
    ja: 'QR コードが見つかりません。モバイルでは文字認識ができないため、PC で試すか URL を直接貼り付けてください。',
    ko: 'QR 코드가 없습니다. 모바일에서는 문자 인식을 지원하지 않으니 PC에서 시도하거나 주소를 직접 붙여넣으세요.',
  ),
  '这张图片没有本地路径，无法交给系统文字识别。': (
    en: 'This image has no local file path for system OCR.',
    ja: 'この画像にはローカルパスがないため、システム OCR を実行できません。',
    ko: '이 이미지에는 로컬 경로가 없어 시스템 문자 인식을 실행할 수 없습니다.',
  ),
  '文字识别没找到地址或请求头，识别到的原文：\n{text}': (
    en: 'No URL or headers found via OCR. Recognized text:\n{text}',
    ja: '文字認識で URL やヘッダーが見つかりませんでした。認識テキスト:\n{text}',
    ko: '문자 인식에서 주소나 헤더를 찾지 못했습니다. 인식된 원문:\n{text}',
  ),
  '文字识别': (
    en: 'OCR',
    ja: '文字認識',
    ko: '문자 인식',
  ),
  '接入失败': (
    en: 'Import failed',
    ja: '取込失敗',
    ko: '가져오기 실패',
  ),
  '已接入「{label}」，但没拉到频道：{reason}': (
    en: 'Added "{label}", but no channels fetched: {reason}',
    ja: '「{label}」を追加しましたがチャンネルを取得できませんでした: {reason}',
    ko: '"{label}"을(를) 추가했으나 채널을 불러오지 못했습니다: {reason}',
  ),
  '列表是空的': (
    en: 'Playlist is empty',
    ja: 'リストが空です',
    ko: '목록이 비어 있습니다',
  ),
  '已接入「{label}」：{count} 个频道，已能在频道页选台播放': (
    en: 'Added "{label}": {count} channels ready in Channels',
    ja: '「{label}」を追加しました: {count} チャンネルを再生できます',
    ko: '"{label}" 추가 완료: {count}개 채널을 채널 탭에서 바로 재생할 수 있습니다',
  ),
  '按台名搜公开索引': (
    en: 'Search Public Indexes',
    ja: '公開インデックス検索',
    ko: '공개 인덱스 검색',
  ),
  '这里内置的只有几个「索引列表在哪」的链接，不含任何频道地址：搜台时当场下载当场解析，候选也只有你勾过、点过「接入」才会落库。': (
    en: 'Only index directory links are built-in (no channel URLs included). Playlists are fetched on demand and only checked items are saved.',
    ja: '内蔵されているのはインデックス一覧のリンクのみで、チャンネル URL は含みません。検索時に取得・解析し、選択した項目のみ保存されます。',
    ko: '내장된 것은 인덱스 위치 링크뿐이며 채널 주소는 포함되지 않습니다. 검색 시 즉시 내려받아 파싱하며 선택한 항목만 저장됩니다.',
  ),
  '索引列表地址': (
    en: 'Index Playlist URL',
    ja: 'インデックス URL',
    ko: '인덱스 목록 주소',
  ),
  '填列表地址直接搜；填网页地址就先按下面的按钮读出它给的列表地址': (
    en: 'Enter a playlist URL to search directly, or a web page URL and click Scan below.',
    ja: 'リスト URL を入力して直接検索、またはウェブページ URL を入力して下のボタンで抽出してください。',
    ko: '목록 주소를 입력해 바로 검색하거나, 웹 페이지 주소라면 아래 버튼으로 목록 주소를 읽어오세요.',
  ),
  '从上面这个地址的网页里读出订阅地址': (
    en: 'Extract playlist links from the web page above',
    ja: '上のウェブページからプレイリスト URL を抽出',
    ko: '위 웹 페이지에서 재생목록 주소 추출',
  ),
  '读网页': (
    en: 'Scan Page',
    ja: 'ページ読込',
    ko: '페이지 읽기',
  ),
  '点一下填进地址栏': (
    en: 'Tap to fill URL field',
    ja: 'タップして URL 欄に入力',
    ko: '눌러서 주소창에 채우기',
  ),
  '台名': (
    en: 'Channel Name',
    ja: 'チャンネル名',
    ko: '채널명',
  ),
  '例如 CCTV-1': (
    en: 'e.g. CCTV-1',
    ja: '例: CCTV-1',
    ko: '예: CCTV-1',
  ),
  '取列表中…': (
    en: 'Fetching…',
    ja: '取得中…',
    ko: '불러오는 중…',
  ),
  '搜索': (
    en: 'Search',
    ja: '検索',
    ko: '검색',
  ),
  '候选 {total} 行，已勾 {picked} 行': (
    en: '{total} matches · {picked} selected',
    ja: '候補 {total} 件 · {picked} 件選択',
    ko: '후보 {total}개 · {picked}개 선택',
  ),
  '全选': (
    en: 'Select All',
    ja: 'すべて選択',
    ko: '전체 선택',
  ),
  '接入所选': (
    en: 'Import Selected',
    ja: '選択を取込',
    ko: '선택 가져오기',
  ),
  '接入所选（{count}）': (
    en: 'Import ({count})',
    ja: '選択を取込（{count}）',
    ko: '선택 가져오기 ({count})',
  ),
  '只复制这一行地址': (
    en: 'Copy this stream URL',
    ja: 'この URL のみコピー',
    ko: '이 주소만 복사',
  ),
  '已复制这一行的地址': (
    en: 'Stream URL copied',
    ja: 'この行の URL をコピーしました',
    ko: '이 줄의 주소를 복사했습니다',
  ),
  '全部': (
    en: 'All',
    ja: 'すべて',
    ko: '전체',
  ),
  '按台名或官网 pid 过滤': (
    en: 'Filter by name or pid',
    ja: '名前または pid で絞り込み',
    ko: '이름 또는 pid로 필터',
  ),
  '清空过滤': (
    en: 'Clear filter',
    ja: 'フィルタをクリア',
    ko: '필터 지우기',
  ),
  '{total} 个官网免费开放的台：央视、CGTN、卫视与教育台。画面由央视频官方播放器取流和解码，本机不抓流、不录制；付费轮播与美洲/欧洲版不在列表里。': (
    en: '{total} official free-to-air channels (CCTV, CGTN, provincial & education). Rendered via the official player with no local stream capture.',
    ja: '{total} 局の公式無料チャンネル（CCTV・CGTN・衛星・教育）。公式プレーヤーで再生し、ローカルでのキャプチャや録画は行いません。',
    ko: '{total}개의 공식 무료 채널(CCTV, CGTN, 위성, 교육). 공식 플레이어로 재생되며 로컬 스트림 캡처나 녹화를 하지 않습니다.',
  ),
  '继续观看 · {label}': (
    en: 'Resume · {label}',
    ja: '視聴を続ける · {label}',
    ko: '이어보기 · {label}',
  ),
  '打开 {label}': (
    en: 'Open {label}',
    ja: '{label} を開く',
    ko: '{label} 열기',
  ),
  '收藏这个台': (
    en: 'Favorite channel',
    ja: 'お気に入りに追加',
    ko: '즐겨찾기 추가',
  ),
  '没有匹配「{query}」的免费台。': (
    en: 'No free channels matching "{query}".',
    ja: '「{query}」に一致する無料チャンネルがありません。',
    ko: '"{query}"와 일치하는 무료 채널이 없습니다.',
  ),
  '还没有收藏：在台名右侧点星标，或在播放页的频道面板里收藏。': (
    en: 'No favorites yet. Tap the star next to a channel to add it.',
    ja: 'お気に入りはまだありません。チャンネル横の星アイコンをタップして追加できます。',
    ko: '즐겨찾기가 아직 없습니다. 채널 옆 별표를 눌러 추가하세요.',
  ),
  '目录是空的。': (
    en: 'Catalog is empty.',
    ja: 'カタログは空です。',
    ko: '목록이 비어 있습니다.',
  ),
  '正在切换…': (
    en: 'Switching…',
    ja: '切替中…',
    ko: '전환 중…',
  ),
  '切到 {label} 超时：官方页 25 秒内没有给出新画面。': (
    en: 'Timed out switching to {label}: official page did not respond within 25s.',
    ja: '{label} への切替がタイムアウトしました（25 秒以内に映像が出ませんでした）。',
    ko: '{label}(으)로 전환 시간 초과: 25초 내에 공식 페이지 응답이 없습니다.',
  ),
  '官方页还没准备好，没法切换。': (
    en: 'Official page is not ready yet.',
    ja: '公式ページの準備がまだ整っていません。',
    ko: '공식 페이지가 아직 준비되지 않았습니다.',
  ),
  '官方页加载失败：{error}': (
    en: 'Official page failed to load: {error}',
    ja: '公式ページの読み込みに失敗しました: {error}',
    ko: '공식 페이지 로드 실패: {error}',
  ),
  '已切到官方直播': (
    en: 'Switched to Official Live',
    ja: '公式ライブに切り替えました',
    ko: '공식 라이브로 전환됨',
  ),
  '已切到官方直播 · {quality}': (
    en: 'Switched to Official Live · {quality}',
    ja: '公式ライブに切替 · {quality}',
    ko: '공식 라이브로 전환 · {quality}',
  ),
  '切换失败': (
    en: 'Switch failed',
    ja: '切替失敗',
    ko: '전환 실패',
  ),
  '输入频道号': (
    en: 'Enter channel number',
    ja: 'チャンネル番号を入力',
    ko: '채널 번호 입력',
  ),
  '按 Enter 确认，或等 1 秒': (
    en: 'Press Enter or wait 1s',
    ja: 'Enter で確定、または 1 秒待機',
    ko: 'Enter로 확인 또는 1초 대기',
  ),
  '没有第 {num} 台': (
    en: 'No channel #{num}',
    ja: '第 {num} チャンネルはありません',
    ko: '{num}번 채널이 없습니다',
  ),
  '官网免费台共 {total} 个': (
    en: '{total} official free channels total',
    ja: '公式無料チャンネルは計 {total} 局です',
    ko: '공식 무료 채널은 총 {total}개입니다',
  ),
  '官方播放器还没就绪': (
    en: 'Official player not ready yet',
    ja: '公式プレーヤーの準備がまだ整っていません',
    ko: '공식 플레이어가 아직 준비되지 않았습니다',
  ),
  '继续播放': (
    en: 'Resumed',
    ja: '再生再開',
    ko: '재생 계속',
  ),
  '已暂停': (
    en: 'Paused',
    ja: '一時停止',
    ko: '일시정지됨',
  ),
  '音量 {value}%': (
    en: 'Volume {value}%',
    ja: '音量 {value}%',
    ko: '음량 {value}%',
  ),
  '已静音': (
    en: 'Muted',
    ja: 'ミュート',
    ko: '음소거됨',
  ),
  '亮度 {value}%': (
    en: 'Brightness {value}%',
    ja: '明るさ {value}%',
    ko: '밝기 {value}%',
  ),
  '已收藏 {label}': (
    en: 'Favorited {label}',
    ja: '{label} をお気に入りに追加しました',
    ko: '{label} 즐겨찾기 추가됨',
  ),
  '已取消收藏 {label}': (
    en: 'Unfavorited {label}',
    ja: '{label} をお気に入りから解除しました',
    ko: '{label} 즐겨찾기 해제됨',
  ),
  '没能调起系统浏览器': (
    en: 'Could not launch system browser',
    ja: 'システムブラウザを起動できませんでした',
    ko: '시스템 브라우저를 열 수 없습니다',
  ),
  '官方页地址已复制到剪贴板': (
    en: 'Official page URL copied',
    ja: '公式ページの URL をコピーしました',
    ko: '공식 페이지 주소가 복사되었습니다',
  ),
  '没有接入节目单：把带 XMLTV 的订阅源接进来后，这里会显示节目。': (
    en: 'No EPG connected: add a source with XMLTV to display programmes here.',
    ja: '番組表が未設定です。XMLTV 対応ソースを追加すると番組が表示されます。',
    ko: '연결된 편성표가 없습니다. XMLTV가 포함된 소스를 추가하면 여기에 표시됩니다.',
  ),
  '订阅里的「{name}」还没匹配到 XMLTV 节目单；到「节目单」页刷新一次再回来。': (
    en: '"{name}" has not matched an XMLTV channel yet; refresh in Guide and return.',
    ja: '「{name}」に一致する XMLTV 番組表がまだありません。「番組表」で更新してください。',
    ko: '"{name}"이(가) XMLTV 편성표와 매칭되지 않았습니다. "편성표"에서 새로고침하세요.',
  ),
  '这个台在已抓取的节目单里没有节目。': (
    en: 'No programmes found for this channel in fetched EPG.',
    ja: '取得済み番組表にこのチャンネルの番組がありません。',
    ko: '가져온 편성표에 이 채널의 프로그램이 없습니다.',
  ),
  '订阅里没有这个台，所以没有对应的节目单；官方页照常播放。': (
    en: 'Channel not in your playlists, so no EPG is shown; official stream plays normally.',
    ja: 'プレイリストにないチャンネルのため番組表はありませんが、公式再生は通常通り行われます。',
    ko: '재생목록에 없는 채널이라 편성표가 없지만 공식 방송은 정상 재생됩니다.',
  ),
  '用系统浏览器打开': (
    en: 'Open in Browser',
    ja: 'ブラウザで開く',
    ko: '브라우저로 열기',
  ),
  '重试': (
    en: 'Retry',
    ja: '再試行',
    ko: '다시 시도',
  ),
  '系统浏览器打开': (
    en: 'Open in Browser',
    ja: 'ブラウザで開く',
    ko: '브라우저로 열기',
  ),
  '正在打开央视频官方直播页…': (
    en: 'Opening CCTV Official Live…',
    ja: 'CCTV 公式ライブページを開いています…',
    ko: 'CCTV 공식 라이브 페이지 여는 중…',
  ),
  '官方播放器正在挂载…': (
    en: 'Mounting official player…',
    ja: '公式プレーヤーを読み込み中…',
    ko: '공식 플레이어 마운트 중…',
  ),
  '官方播放器正在取流…': (
    en: 'Buffering official stream…',
    ja: '公式ストリームを取得中…',
    ko: '공식 스트림 불러오는 중…',
  ),
  '官网响应较慢，仍在等待；可按 Esc 退出后重试': (
    en: 'Official site is slow to respond; press Esc to exit and retry',
    ja: '公式サイトの応答が遅れています。Esc で戻って再試行できます',
    ko: '공식 사이트 응답이 느립니다. Esc를 눌러 나간 후 다시 시도하세요',
  ),
  '官方页没打开：{desc}（{type}）': (
    en: 'Failed to open official page: {desc} ({type})',
    ja: '公式ページを開けませんでした: {desc}（{type}）',
    ko: '공식 페이지 열기 실패: {desc} ({type})',
  ),
  '官方页返回 HTTP {status}，页面可能暂时不可用': (
    en: 'Official page returned HTTP {status}; temporarily unavailable',
    ja: '公式ページが HTTP {status} を返しました。一時的に利用できない可能性があります',
    ko: '공식 페이지가 HTTP {status}을(를) 반환했습니다. 일시적으로 이용할 수 없습니다',
  ),
  '返回': (
    en: 'Back',
    ja: '戻る',
    ko: '뒤로',
  ),
  '这一档用央视频官方直播页播放，画面与解码都由官方页面负责，本机不抓流。Linux 版没有可嵌入的 WebView，改用系统浏览器打开同一个官方页面。': (
    en: 'Plays via the official web player with no local stream capture. Embedded WebView is unavailable on Linux, so it opens in your system browser.',
    ja: '公式ライブページで再生します（ローカルでのキャプチャなし）。Linux 版には組込 WebView がないため、システムブラウザで開きます。',
    ko: '공식 웹 플레이어로 재생하며 로컬 스트림 캡처를 하지 않습니다. Linux에서는 내장 WebView가 없어 시스템 브라우저로 엽니다.',
  ),
  '复制官方页地址': (
    en: 'Copy Official URL',
    ja: '公式 URL をコピー',
    ko: '공식 주소 복사',
  ),
  '返回（Esc）': (
    en: 'Back (Esc)',
    ja: '戻る (Esc)',
    ko: '뒤로 (Esc)',
  ),
  '央视频官方直播页 · 官方画面，本机不抓流': (
    en: 'CCTV Official Live · Direct web playback',
    ja: 'CCTV 公式ライブ · 公式再生（キャプチャなし）',
    ko: 'CCTV 공식 라이브 · 공식 재생',
  ),
  '刷新官方页': (
    en: 'Reload Page',
    ja: 'ページを再読込',
    ko: '페이지 새로고침',
  ),
  '退出全屏': (
    en: 'Exit Fullscreen',
    ja: '全画面終了',
    ko: '전체 화면 종료',
  ),
  '退出全屏（F11）': (
    en: 'Exit Fullscreen (F11)',
    ja: '全画面終了 (F11)',
    ko: '전체 화면 종료 (F11)',
  ),
  '全屏': (
    en: 'Fullscreen',
    ja: '全画面',
    ko: '전체 화면',
  ),
  '全屏（F11）': (
    en: 'Fullscreen (F11)',
    ja: '全画面 (F11)',
    ko: '전체 화면 (F11)',
  ),
  '官方页选项': (
    en: 'Page Options',
    ja: 'ページオプション',
    ko: '페이지 옵션',
  ),
  '上一台（↑ / PageUp）': (
    en: 'Previous (↑ / PageUp)',
    ja: '前のチャンネル (↑ / PageUp)',
    ko: '이전 채널 (↑ / PageUp)',
  ),
  '下一台（↓ / PageDown）': (
    en: 'Next (↓ / PageDown)',
    ja: '次のチャンネル (↓ / PageDown)',
    ko: '다음 채널 (↓ / PageDown)',
  ),
  '取消静音（M）': (
    en: 'Unmute (M)',
    ja: 'ミュート解除 (M)',
    ko: '음소거 해제 (M)',
  ),
  '静音（M）': (
    en: 'Mute (M)',
    ja: 'ミュート (M)',
    ko: '음소거 (M)',
  ),
  '收起频道列表（S）': (
    en: 'Hide Channels (S)',
    ja: 'チャンネル一覧を閉じる (S)',
    ko: '채널 목록 닫기 (S)',
  ),
  '频道列表（S）': (
    en: 'Channels (S)',
    ja: 'チャンネル一覧 (S)',
    ko: '채널 목록 (S)',
  ),
  '收起节目单（E）': (
    en: 'Hide Guide (E)',
    ja: '番組表を閉じる (E)',
    ko: '편성표 닫기 (E)',
  ),
  '节目单（E）': (
    en: 'Guide (E)',
    ja: '番組表 (E)',
    ko: '편성표 (E)',
  ),
  '频道列表': (
    en: 'Channels',
    ja: 'チャンネル一覧',
    ko: '채널 목록',
  ),
  '正在直播 · 官方页': (
    en: 'Live · Official Page',
    ja: 'ライブ中 · 公式ページ',
    ko: '방송 중 · 공식 페이지',
  ),
  '{count} 台': (
    en: '{count} ch',
    ja: '{count} 局',
    ko: '{count}개',
  ),
  '还没有收藏频道\n点每个频道右侧的星标即可收藏': (
    en: 'No favorite channels yet\nTap the star next to any channel to favorite',
    ja: 'お気に入りチャンネルがありません\n各チャンネル右の星マークで追加できます',
    ko: '즐겨찾기한 채널이 없습니다\n각 채널 오른쪽 별표를 눌러 추가하세요',
  ),
  '切换到 {label}': (
    en: 'Switch to {label}',
    ja: '{label} に切替',
    ko: '{label}(으)로 전환',
  ),
  '来自订阅源的 XMLTV · 与官方画面无关': (
    en: 'XMLTV from your sources · independent of official stream',
    ja: 'ソース由来の XMLTV（公式映像とは独立）',
    ko: '소스의 XMLTV · 공식 화면과 무관',
  ),
  '窗口已置顶': (
    en: 'Pinned on top',
    ja: '最前面に固定しました',
    ko: '항상 위에 고정됨',
  ),
  '取消置顶': (
    en: 'Unpinned',
    ja: '最前面固定を解除しました',
    ko: '고정 해제됨',
  ),
  '小窗播放：画面已置顶缩小': (
    en: 'Mini window: pinned & resized',
    ja: 'ミニウィンドウ: 最前面で縮小しました',
    ko: '미니 창: 항상 위 고정 및 축소',
  ),
  '已还原窗口': (
    en: 'Window restored',
    ja: 'ウィンドウを元に戻しました',
    ko: '창 크기 복원됨',
  ),
  '没有在播放的地址': (
    en: 'No active stream URL',
    ja: '再生中の URL がありません',
    ko: '재생 중인 주소가 없습니다',
  ),
  '流地址已复制': (
    en: 'Stream URL copied',
    ja: 'ストリーム URL をコピーしました',
    ko: '스트림 주소 복사됨',
  ),
  '截图失败': (
    en: 'Screenshot failed',
    ja: 'スクリーンショット失敗',
    ko: '스크린샷 실패',
  ),
  '截图已存盘': (
    en: 'Screenshot saved',
    ja: 'スクリーンショットを保存しました',
    ko: '스크린샷 저장됨',
  ),
  '选择字幕文件': (
    en: 'Select subtitle file',
    ja: '字幕ファイルを選択',
    ko: '자막 파일 선택',
  ),
  '打开文件选择器失败：{error}': (
    en: 'Failed to open file picker: {error}',
    ja: 'ファイル選択を開けませんでした: {error}',
    ko: '파일 선택기 열기 실패: {error}',
  ),
  '先起播一路节目，再挂字幕': (
    en: 'Start playback before loading subtitles',
    ja: '先に再生を開始してから字幕を読み込んでください',
    ko: '먼저 재생을 시작한 후 자막을 불러오세요',
  ),
  '已加载字幕：{name}': (
    en: 'Loaded subtitle: {name}',
    ja: '字幕を読み込みました: {name}',
    ko: '자막 불러옴: {name}',
  ),
  '这一台不再自动挂字幕': (
    en: 'Cleared remembered subtitle for this channel',
    ja: 'このチャンネルの自動字幕を解除しました',
    ko: '이 채널의 자동 자막을 해제했습니다',
  ),
  '字幕大小': (
    en: 'Subtitle Size',
    ja: '字幕サイズ',
    ko: '자막 크기',
  ),
  '字号 {size}': (
    en: 'Size {size}',
    ja: 'サイズ {size}',
    ko: '크기 {size}',
  ),
  '画面较小时字幕会按窗口比例一起缩小。': (
    en: 'Subtitles scale proportionally when the window is small.',
    ja: 'ウィンドウが小さい場合、字幕も画面比率に合わせて縮小されます。',
    ko: '창이 작을 때는 자막도 창 비율에 맞춰 함께 작아집니다.',
  ),
  '完成': (
    en: 'Done',
    ja: '完了',
    ko: '완료',
  ),
  '已取消静音': (
    en: 'Unmuted',
    ja: 'ミュート解除',
    ko: '음소거 해제됨',
  ),
  '倍速 {rate}×': (
    en: 'Speed {rate}×',
    ja: '再生速度 {rate}×',
    ko: '배속 {rate}×',
  ),
  '直播流不能快进，点「回直播」对齐最新': (
    en: 'Cannot seek live stream; tap "Live" to jump to edge',
    ja: 'ライブ配信は早送りできません。「ライブに戻る」で最新に合わせます',
    ko: '실시간 스트림은 탐색할 수 없습니다. "실시간으로"를 눌러 맞추세요',
  ),
  '后退 {sec} 秒': (
    en: 'Rewind {sec}s',
    ja: '{sec} 秒戻す',
    ko: '{sec}초 뒤로',
  ),
  '前进 {sec} 秒': (
    en: 'Forward {sec}s',
    ja: '{sec} 秒進む',
    ko: '{sec}초 앞으로',
  ),
  '2× 快放中': (
    en: '2× Speed',
    ja: '2× 早送り中',
    ko: '2× 배속 재생 중',
  ),
  '频道 {num}': (
    en: 'Channel {num}',
    ja: 'チャンネル {num}',
    ko: '채널 {num}',
  ),
  '列表里没有第 {num} 台（共 {total} 台）': (
    en: 'No channel #{num} ({total} total)',
    ja: '第 {num} 局はありません（全 {total} 局）',
    ko: '{num}번 채널이 없습니다 (총 {total}개)',
  ),
  '这一场不支持回看：{title}': (
    en: 'Catchup unavailable for {title}',
    ja: '見逃し再生非対応: {title}',
    ko: '다시보기 미지원: {title}',
  ),
  '已对齐直播 {title}': (
    en: 'Synced to live: {title}',
    ja: 'ライブに同期: {title}',
    ko: '실시간 동기화됨: {title}',
  ),
  '回看 {time} {title}': (
    en: 'Catchup {time} {title}',
    ja: '見逃し {time} {title}',
    ko: '다시보기 {time} {title}',
  ),
  '下一帧（已暂停）': (
    en: 'Next frame (paused)',
    ja: '次のフレーム（一時停止）',
    ko: '다음 프레임 (일시정지)',
  ),
  '上一帧（已暂停）': (
    en: 'Previous frame (paused)',
    ja: '前のフレーム（一時停止）',
    ko: '이전 프레임 (일시정지)',
  ),
  '直播流不能逐帧': (
    en: 'Frame-step unavailable on live streams',
    ja: 'ライブ配信ではコマ送りできません',
    ko: '실시간 스트림에서는 프레임 이동이 불가합니다',
  ),
  '画面比例与倍速已复位': (
    en: 'Aspect ratio and speed reset',
    ja: '画面比率と再生速度をリセットしました',
    ko: '화면 비율 및 배속이 초기화되었습니다',
  ),
  '没有正在播放的频道': (
    en: 'No channel playing',
    ja: '再生中のチャンネルはありません',
    ko: '재생 중인 채널이 없습니다',
  ),
  '还没有画面数据（已等 {elapsed} 秒），{limit} 秒仍无数据会自动重开这一路': (
    en: 'Waiting for video data ({elapsed}s); auto-restarting in {limit}s if stalled',
    ja: '映像データ待機中（{elapsed} 秒経過）。{limit} 秒以内に届かない場合は自動再接続します',
    ko: '영상 데이터 대기 중 ({elapsed}초 경과). {limit}초 후에도 데이터가 없으면 자동으로 다시 엽니다',
  ),
  '媒体信息（I）': (
    en: 'Media Info (I)',
    ja: 'メディア情報 (I)',
    ko: '미디어 정보 (I)',
  ),
  '截图并存盘': (
    en: 'Save Screenshot',
    ja: 'スクリーンショット保存',
    ko: '스크린샷 저장',
  ),
  '投屏到电视（DLNA）': (
    en: 'Cast to TV (DLNA)',
    ja: 'テレビにキャスト (DLNA)',
    ko: 'TV로 캐스트 (DLNA)',
  ),
  '这一路不是网络地址，DLNA 设备取不到': (
    en: 'Not a network URL; DLNA devices cannot access local streams',
    ja: 'ネットワーク URL ではないため DLNA 機器で再生できません',
    ko: '네트워크 주소가 아니어서 DLNA 기기에서 재생할 수 없습니다',
  ),
  '正在播放': (
    en: 'Now Playing',
    ja: '再生中',
    ko: '재생 중',
  ),
  '已投屏到 {name}': (
    en: 'Casting to {name}',
    ja: '{name} にキャスト中',
    ko: '{name}에 캐스트됨',
  ),
  '已停止投屏，本机继续播放': (
    en: 'Stopped casting; resumed locally',
    ja: 'キャストを停止し、ローカル再生を再開しました',
    ko: '캐스트 중지됨, 로컬 재생 계속',
  ),
  '已停止投屏': (
    en: 'Stopped casting',
    ja: 'キャストを停止しました',
    ko: '캐스트 중지됨',
  ),
  '媒体信息': (
    en: 'Media Info',
    ja: 'メディア情報',
    ko: '미디어 정보',
  ),
  '还没探到这一路的参数，通常是没有视频帧或流还在缓冲。': (
    en: 'Stream info not yet available (no video frames or still buffering).',
    ja: 'ストリーム情報をまだ取得できていません（映像フレームがないかバッファ中）。',
    ko: '스트림 정보를 아직 감지하지 못했습니다 (영상 프레임 없음 또는 버퍼링 중).',
  ),
  '源：{source}': (
    en: 'Source: {source}',
    ja: 'ソース: {source}',
    ko: '소스: {source}',
  ),
  '换源：这一台的其他同名来源': (
    en: 'Switch Source: other routes for this channel',
    ja: 'ソース切替: 同名チャンネルの別系統',
    ko: '소스 전환: 이 채널의 다른 경로',
  ),
  '换源': (
    en: 'Switch Source',
    ja: 'ソース切替',
    ko: '소스 전환',
  ),
  '央视频官方直播（不抓流、官方解码）': (
    en: 'CCTV Official Live (direct web playback)',
    ja: 'CCTV 公式ライブ（公式再生）',
    ko: 'CCTV 공식 라이브 (공식 재생)',
  ),
  '收藏这一台': (
    en: 'Favorite this channel',
    ja: 'このチャンネルをお気に入り',
    ko: '이 채널 즐겨찾기',
  ),
  '更多播放设置': (
    en: 'More Playback Settings',
    ja: '再生設定',
    ko: '재생 설정 더보기',
  ),
  '这一路此刻没有任何数据进来（demuxer 实测）：画面卡住是上游不出货': (
    en: '0 B/s incoming (demuxer): freeze is caused by upstream stall',
    ja: '入力 0 B/s（demuxer 実測）: 上流からのデータ停止が原因です',
    ko: '현재 수신 데이터 없음 (demuxer 실측): 업스트림 중단으로 인한 멈춤입니다',
  ),
  '这一路此刻的输入速率（demuxer 实测）': (
    en: 'Current input bitrate (demuxer)',
    ja: '現在の入力レート（demuxer 実測）',
    ko: '현재 입력 속도 (demuxer 실측)',
  ),
  '{msg}（正在第 {attempt} 次重连，共 {max} 次）': (
    en: '{msg} (reconnecting {attempt}/{max})',
    ja: '{msg}（再接続中 {attempt}/{max}）',
    ko: '{msg} (재연결 시도 {attempt}/{max})',
  ),
  '{msg}（已自动重连 {max} 次仍打不开）': (
    en: '{msg} (failed after {max} reconnect attempts)',
    ja: '{msg}（{max} 回自動再接続しましたが開けませんでした）',
    ko: '{msg} ({max}회 자동 재연결 실패)',
  ),
  '改用其他源的同名台（记住这条地址）': (
    en: 'Switch to alternate source (remember URL)',
    ja: '他ソースの同名局に切替（URL を記憶）',
    ko: '다른 소스의 동일 채널 사용 (주소 기억)',
  ),
  '改用央视频官方直播（不抓流）': (
    en: 'Switch to CCTV Official Live',
    ja: 'CCTV 公式ライブに切替',
    ko: 'CCTV 공식 라이브로 전환',
  ),
  '音轨': (
    en: 'Audio Track',
    ja: '音声トラック',
    ko: '오디오 트랙',
  ),
  '字幕': (
    en: 'Subtitles',
    ja: '字幕',
    ko: '자막',
  ),
  '退出全屏（F）': (
    en: 'Exit Fullscreen (F)',
    ja: '全画面終了 (F)',
    ko: '전체 화면 종료 (F)',
  ),
  '全屏（F）': (
    en: 'Fullscreen (F)',
    ja: '全画面 (F)',
    ko: '전체 화면 (F)',
  ),
  '前进 10 秒（→）': (
    en: 'Forward 10s (→)',
    ja: '10 秒進む (→)',
    ko: '10초 앞으로 (→)',
  ),
  '后退 10 秒（←）': (
    en: 'Rewind 10s (←)',
    ja: '10 秒戻す (←)',
    ko: '10초 뒤로 (←)',
  ),
  '暂停（空格）': (
    en: 'Pause (Space)',
    ja: '一時停止 (Space)',
    ko: '일시정지 (Space)',
  ),
  '继续（空格）': (
    en: 'Resume (Space)',
    ja: '再生 (Space)',
    ko: '계속 재생 (Space)',
  ),
  '上一台': (
    en: 'Previous',
    ja: '前のチャンネル',
    ko: '이전 채널',
  ),
  '下一台': (
    en: 'Next',
    ja: '次のチャンネル',
    ko: '다음 채널',
  ),
  '取消静音': (
    en: 'Unmute',
    ja: 'ミュート解除',
    ko: '음소거 해제',
  ),
  '静音': (
    en: 'Mute',
    ja: 'ミュート',
    ko: '음소거',
  ),
  '上一台（PageUp）': (
    en: 'Previous (PageUp)',
    ja: '前のチャンネル (PageUp)',
    ko: '이전 채널 (PageUp)',
  ),
  '下一台（PageDown）': (
    en: 'Next (PageDown)',
    ja: '次のチャンネル (PageDown)',
    ko: '다음 채널 (PageDown)',
  ),
  '快退 10 秒': (
    en: 'Rewind 10s',
    ja: '10 秒戻す',
    ko: '10초 뒤로',
  ),
  '快进 10 秒': (
    en: 'Forward 10s',
    ja: '10 秒進む',
    ko: '10초 앞으로',
  ),
  '收起频道列表': (
    en: 'Hide Channels',
    ja: 'チャンネル一覧を閉じる',
    ko: '채널 목록 닫기',
  ),
  '收起节目单': (
    en: 'Hide Guide',
    ja: '番組表を閉じる',
    ko: '편성표 닫기',
  ),
  '回直播': (
    en: 'Live',
    ja: 'ライブへ',
    ko: '실시간으로',
  ),
  '截图、地址与窗口': (
    en: 'Screenshot, URL & Window',
    ja: 'スクショ・URL・ウィンドウ',
    ko: '스크린샷, 주소 및 창',
  ),
  '取消窗口置顶': (
    en: 'Unpin Window',
    ja: '最前面固定を解除',
    ko: '창 항상 위 해제',
  ),
  '窗口置顶': (
    en: 'Pin Window on Top',
    ja: 'ウィンドウを最前面に固定',
    ko: '창 항상 위 고정',
  ),
  '还原窗口大小': (
    en: 'Restore Window',
    ja: 'ウィンドウサイズを戻す',
    ko: '창 크기 복원',
  ),
  '小窗播放': (
    en: 'Mini Window',
    ja: 'ミニウィンドウ',
    ko: '미니 창',
  ),
  '倍速': (
    en: 'Speed',
    ja: '倍速',
    ko: '배속',
  ),
  '加载字幕文件…': (
    en: 'Load Subtitle File…',
    ja: '字幕ファイルを読み込む…',
    ko: '자막 파일 불러오기…',
  ),
  '字幕大小 {size}': (
    en: 'Subtitle Size {size}',
    ja: '字幕サイズ {size}',
    ko: '자막 크기 {size}',
  ),
  '移除这一台的字幕': (
    en: 'Remove Channel Subtitle',
    ja: 'このチャンネルの字幕を削除',
    ko: '이 채널 자막 제거',
  ),
  '轨道 {id}': (
    en: 'Track {id}',
    ja: 'トラック {id}',
    ko: '트랙 {id}',
  ),
  '这一路没有内嵌字幕，可以挂一条外置字幕': (
    en: 'No embedded subtitles; you can load an external subtitle file',
    ja: '内蔵字幕がありません。外部字幕ファイルを読み込めます',
    ko: '내장 자막이 없습니다. 외부 자막 파일을 불러올 수 있습니다',
  ),
  '支持 .srt / .vtt / .ass / .ssa，这一台下次播放自动挂上': (
    en: 'Supports .srt / .vtt / .ass / .ssa; remembered for this channel',
    ja: '.srt / .vtt / .ass / .ssa に対応。次回再生時も自動で読み込みます',
    ko: '.srt / .vtt / .ass / .ssa 지원, 다음 재생 시 자동 적용됩니다',
  ),
  '这一路没有可选轨道': (
    en: 'No selectable tracks available',
    ja: '選択可能なトラックがありません',
    ko: '선택 가능한 트랙이 없습니다',
  ),
  '画面比例': (
    en: 'Aspect Ratio',
    ja: '画面比率',
    ko: '화면 비율',
  ),
  '播放设置': (
    en: 'Playback Settings',
    ja: '再生設定',
    ko: '재생 설정',
  ),
  '这一台在启用源里的其他同名路': (
    en: 'Other enabled routes for this channel',
    ja: '有効なソース内の同名ルート',
    ko: '활성화된 소스의 다른 동일 경로',
  ),
  '官方页面播放，本机不抓流': (
    en: 'Official web player, no local capture',
    ja: '公式ページ再生・ローカル取得なし',
    ko: '공식 페이지 재생, 로컬 캡처 없음',
  ),
  'DLNA 渲染设备 · 投递当前这一路': (
    en: 'DLNA renderer · cast current stream',
    ja: 'DLNA レンダラー · 現在のストリームを送信',
    ko: 'DLNA 렌더러 · 현재 스트림 전송',
  ),
  '回到直播': (
    en: 'Back to Live',
    ja: 'ライブに戻る',
    ko: '실시간으로 돌아가기',
  ),
  '结束这一段回看，回到这一台的实时画面': (
    en: 'Exit catchup and return to live stream',
    ja: '見逃し再生を終了してライブ映像に戻ります',
    ko: '다시보기를 종료하고 실시간 화면으로 돌아갑니다',
  ),
  '音量与亮度': (
    en: 'Volume & Brightness',
    ja: '音量と明るさ',
    ko: '음량 및 밝기',
  ),
  '两个滑条一起调；手机音量跟系统媒体流同一档': (
    en: 'Adjust both sliders; mobile volume syncs with system media',
    ja: '音量と明るさを調整（モバイル音量はシステム連動）',
    ko: '두 슬라이더를 함께 조절 (모바일 음량은 시스템 미디어와 연동)',
  ),
  '按节目单选择这一台可回看的场次': (
    en: 'Pick a past programme from EPG for catchup',
    ja: '番組表から見逃し再生する番組を選択',
    ko: '편성표에서 다시보기할 프로그램 선택',
  ),
  '画中画': (
    en: 'Picture-in-Picture',
    ja: 'ピクチャ・イン・ピクチャ',
    ko: '화면 속 화면 (PiP)',
  ),
  '切到系统小窗，画面继续播放': (
    en: 'Continue playback in floating window',
    ja: 'システム小窓に切り替えて再生を継続',
    ko: '시스템 작은 창으로 전환해 재생 계속',
  ),
  '系统没有进入画中画（需 Android 8.0 以上）': (
    en: 'PiP failed to start (requires Android 8.0+)',
    ja: 'PiP に移行できませんでした（Android 8.0 以上が必要）',
    ko: 'PiP 모드로 전환하지 못했습니다 (Android 8.0 이상 필요)',
  ),
  '清晰度': (
    en: 'Quality',
    ja: '画質',
    ko: '화질',
  ),
  '画面填满屏幕': (
    en: 'Fill Screen',
    ja: '画面いっぱいに表示',
    ko: '화면 채우기',
  ),
  '打开会裁掉超出画面的部分': (
    en: 'Crops edges to fill the display',
    ja: '画面からはみ出る部分をトリミングします',
    ko: '화면을 채우기 위해 가장자리를 자릅니다',
  ),
  '存到录像目录下的「截图」': (
    en: 'Saved to Screenshots folder',
    ja: '録画フォルダ内の「Screenshots」に保存',
    ko: '녹화 폴더 내 스크린샷 폴더에 저장',
  ),
  '音量': (
    en: 'Volume',
    ja: '音量',
    ko: '음량',
  ),
  '亮度': (
    en: 'Brightness',
    ja: '明るさ',
    ko: '밝기',
  ),
  '回看 · {name}': (
    en: 'Catchup · {name}',
    ja: '見逃し · {name}',
    ko: '다시보기 · {name}',
  ),
  '这一路没有可回看的节目：要源声明 catchup，且 EPG 里有历史节目单。': (
    en: 'No catchup programmes available (requires catchup tag and past EPG data).',
    ja: '見逃し再生可能な番組がありません（catchup 指定と過去番組表が必要）。',
    ko: '다시보기 가능한 프로그램이 없습니다 (catchup 태그와 과거 편성표 필요).',
  ),
  '这一天的节目单不在回看窗口里。': (
    en: 'This day is outside the catchup window.',
    ja: 'この日は見逃し対象期間外です。',
    ko: '이 날짜는 다시보기 기간에 포함되지 않습니다.',
  ),
  '明天': (
    en: 'Tomorrow',
    ja: '明日',
    ko: '내일',
  ),
  '没有匹配的频道': (
    en: 'No matching channels',
    ja: '一致するチャンネルがありません',
    ko: '일치하는 채널이 없습니다',
  ),
  '收起搜索': (
    en: 'Hide Search',
    ja: '検索を閉じる',
    ko: '검색 닫기',
  ),
  '搜索频道': (
    en: 'Search Channels',
    ja: 'チャンネル検索',
    ko: '채널 검색',
  ),
  '没有在播的台': (
    en: 'No channel playing',
    ja: '再生中のチャンネルなし',
    ko: '재생 중인 채널 없음',
  ),
  '暂时没有正在播放的频道': (
    en: 'No active channel playback',
    ja: '現在再生中のチャンネルはありません',
    ko: '현재 재생 중인 채널이 없습니다',
  ),
  '正在直播 · 订阅源': (
    en: 'Live · Playlist Source',
    ja: 'ライブ中 · ソース',
    ko: '방송 중 · 구독 소스',
  ),
  '切换到 {name}': (
    en: 'Switch to {name}',
    ja: '{name} に切替',
    ko: '{name}(으)로 전환',
  ),
  '选择日期': (
    en: 'Select Date',
    ja: '日付を選択',
    ko: '날짜 선택',
  ),
  '这一路没有对齐的节目单\n先在「节目单」页抓取 EPG，或在「源」页核对 tvg-id': (
    en: 'No EPG matched for this stream\nFetch EPG in Guide or check tvg-id in Sources',
    ja: 'この系統に一致する番組表がありません\n「番組表」で取得するか「ソース」で tvg-id を確認してください',
    ko: '이 경로와 매칭된 편성표가 없습니다\n"편성표"에서 EPG를 가져오거나 "소스"에서 tvg-id를 확인하세요',
  ),
  '这一天没有节目': (
    en: 'No programmes on this day',
    ja: 'この日の番組はありません',
    ko: '이 날짜에 프로그램이 없습니다',
  ),
  '收起{title}': (
    en: 'Hide {title}',
    ja: '{title}を閉じる',
    ko: '{title} 닫기',
  ),
  '搜索台名或 tvg-id': (
    en: 'Search name or tvg-id',
    ja: 'チャンネル名・tvg-id を検索',
    ko: '채널명 또는 tvg-id 검색',
  ),
  '正在查这一台在启用源里的其他同名路…': (
    en: 'Searching other enabled sources for routes…',
    ja: '他の有効なソースから同名ルートを検索中…',
    ko: '활성화된 다른 소스에서 동일 채널 경로 검색 중…',
  ),
  '查不到这一台的来源：{error}': (
    en: 'Failed to query sources: {error}',
    ja: 'ソースを取得できませんでした: {error}',
    ko: '소스 조회 실패: {error}',
  ),
  '共 {count} 路。点一路立即换过去；收藏、记录与字幕仍按这一台记。': (
    en: '{count} routes total. Tap one to switch; favorites, history & subtitles stay linked.',
    ja: '計 {count} 系統。タップで即座に切り替わります（お気に入り・履歴・字幕は共通）。',
    ko: '총 {count}개 경로. 누르면 즉시 전환되며 즐겨찾기, 기록, 자막은 유지됩니다.',
  ),
  '其他启用的源里没有这一台的同名路，目前只有这一路。': (
    en: 'No other enabled sources carry this channel; only 1 route available.',
    ja: '他の有効なソースに同名チャンネルはありません（現在 1 系統のみ）。',
    ko: '다른 활성화된 소스에 동일 채널이 없어 현재 이 경로만 있습니다.',
  ),
  '以后默认走选中的这一路': (
    en: 'Always use selected route by default',
    ja: '今後は選択したルートを既定にする',
    ko: '앞으로 선택한 경로를 기본으로 사용',
  ),
  '只改「同名合并」这一行默认播哪一路，不改订阅里的地址': (
    en: 'Updates only the default merged route; original playlist URLs stay unchanged',
    ja: '「同名統合」での既定ルートのみ変更し、元の URL は変更しません',
    ko: '"이름 통합" 행의 기본 재생 경로만 바꾸며 원본 주소는 수정하지 않습니다',
  ),
  '正在播': (
    en: 'Playing',
    ja: '再生中',
    ko: '재생 중',
  ),
  '抽检没通过': (
    en: 'Probe failed',
    ja: '疎通不可',
    ko: '점검 실패',
  ),
  '展开侧栏': (
    en: 'Expand Sidebar',
    ja: 'サイドバーを展開',
    ko: '사이드바 펼치기',
  ),
  '收起侧栏': (
    en: 'Collapse Sidebar',
    ja: 'サイドバーを折りたたむ',
    ko: '사이드바 접기',
  ),
  '面材质：跟随 Mica': (
    en: 'Surface: Mica',
    ja: '材質: Mica',
    ko: '표면: Mica',
  ),
  '面材质：实心': (
    en: 'Surface: Solid',
    ja: '材質: ソリッド',
    ko: '표면: 단색',
  ),
  '{label}（点按切换）': (
    en: '{label} (tap to toggle)',
    ja: '{label}（タップで切替）',
    ko: '{label} (눌러서 전환)',
  ),
  '无源': (
    en: 'No Sources',
    ja: 'ソースなし',
    ko: '소스 없음',
  ),
  '还没有订阅源': (
    en: 'No sources yet',
    ja: 'ソースがありません',
    ko: '소스가 없습니다',
  ),
  '{enabled}/{total} 源': (
    en: '{enabled}/{total} sources',
    ja: '{enabled}/{total} ソース',
    ko: '{enabled}/{total} 소스',
  ),
  '已连接 {enabled} 个源': (
    en: '{enabled} sources connected',
    ja: '{enabled} 件接続済み',
    ko: '{enabled}개 소스 연결됨',
  ),
  '已连接 {enabled} 个源 / 共 {total} 个': (
    en: '{enabled} of {total} sources connected',
    ja: '{enabled} / {total} ソース接続済み',
    ko: '{enabled} / {total}개 소스 연결됨',
  ),
  '到「源」页添加 M3U 地址或挂载本机脚本': (
    en: 'Go to Sources to add M3U URLs or local scripts',
    ja: '「ソース」で M3U URL またはローカルスクリプトを追加',
    ko: '"소스" 탭에서 M3U 주소 또는 로컬 스크립트를 추가하세요',
  ),
  ' · {count} 台': (
    en: ' · {count} ch',
    ja: ' · {count} 局',
    ko: ' · {count}개',
  ),
  '正在直播': (
    en: 'Live',
    ja: 'ライブ中',
    ko: '방송 중',
  ),
  '点播播放': (
    en: 'Playing VOD',
    ja: 'VOD 再生中',
    ko: 'VOD 재생 중',
  ),
  '本机脚本服务': (
    en: 'Local Script Services',
    ja: 'ローカルスクリプトサービス',
    ko: '로컬 스크립트 서비스',
  ),
  '登记脚本': (
    en: 'Register Script',
    ja: 'スクリプト登録',
    ko: '스크립트 등록',
  ),
  '把 .py / .php 当本地 HTTP 服务常驻运行，起来后可以直接把它的订阅地址加进源列表；关掉应用会停掉子进程。脚本内容不会被修改，执行的是本机文件。': (
    en: 'Run .py / .php files as local HTTP services and subscribe to their playlist URLs. Child processes stop when the app exits.',
    ja: '.py / .php をローカル HTTP サービスとして常駐起動し、出力される URL をソースに追加できます。アプリ終了時に停止します。',
    ko: '.py / .php 파일을 로컬 HTTP 서비스로 상주 실행하고 출력 주소를 소스로 구독할 수 있습니다. 앱 종료 시 함께 중지됩니다.',
  ),
  '还没有登记脚本。登记后点「启动」，端口和接口会自动探出来。': (
    en: 'No scripts registered yet. Register one and click Start; ports and endpoints are detected automatically.',
    ja: '登録済みスクリプトはありません。登録後に「起動」を押すとポートとエンドポイントが自動検出されます。',
    ko: '등록된 스크립트가 없습니다. 등록 후 시작을 누르면 포트와 엔드포인트가 자동 감지됩니다.',
  ),
  '选择要常驻运行的脚本': (
    en: 'Select script to run as service',
    ja: '常駐起動するスクリプトを選択',
    ko: '상주 실행할 스크립트 선택',
  ),
  '登记脚本服务': (
    en: 'Register Script Service',
    ja: 'スクリプトサービス登録',
    ko: '스크립트 서비스 등록',
  ),
  '名称': (
    en: 'Name',
    ja: '名前',
    ko: '이름',
  ),
  '留空用文件名': (
    en: 'Leave blank to use filename',
    ja: '空欄でファイル名を使用',
    ko: '비워 두면 파일명 사용',
  ),
  '端口': (
    en: 'Port',
    ja: 'ポート',
    ko: '포트',
  ),
  'PHP 必填默认留空自动分配；Python 脚本多用自己写死的端口，留空即可': (
    en: 'Leave blank to auto-assign for PHP; Python scripts usually bind their own port',
    ja: 'PHP は空欄で自動割当。Python は通常スクリプト内の固定ポートを使うため空欄で構いません',
    ko: 'PHP는 비워 두면 자동 할당되며 Python 스크립트는 보통 자체 포트를 사용하므로 비워 두세요',
  ),
  '允许局域网访问': (
    en: 'Allow LAN Access',
    ja: 'LAN アクセスを許可',
    ko: 'LAN 접근 허용',
  ),
  '绑定 0.0.0.0，同一网络里的其他设备也能订阅': (
    en: 'Bind 0.0.0.0 so other devices on the same network can subscribe',
    ja: '0.0.0.0 にバインドし、同一ネットワークの他端末からも購読可能にします',
    ko: '0.0.0.0에 바인딩하여 같은 네트워크의 다른 기기에서도 구독할 수 있습니다',
  ),
  '已登记：{name}': (
    en: 'Registered: {name}',
    ja: '登録しました: {name}',
    ko: '등록됨: {name}',
  ),
  '登记': (
    en: 'Register',
    ja: '登録',
    ko: '등록',
  ),
  '停止服务': (
    en: 'Stop Service',
    ja: 'サービス停止',
    ko: '서비스 중지',
  ),
  '启动服务': (
    en: 'Start Service',
    ja: 'サービス開始',
    ko: '서비스 시작',
  ),
  '已订阅 {uri}': (
    en: 'Subscribed {uri}',
    ja: '購読しました: {uri}',
    ko: '구독됨: {uri}',
  ),
  '订阅为源': (
    en: 'Add as Source',
    ja: 'ソースとして購読',
    ko: '소스로 구독',
  ),
  '删除登记': (
    en: 'Remove',
    ja: '登録解除',
    ko: '등록 삭제',
  ),
  '已运行 {duration}': (
    en: 'Uptime {duration}',
    ja: '稼働時間 {duration}',
    ko: '실행 시간 {duration}',
  ),
  '端口 {port}': (
    en: 'Port {port}',
    ja: 'ポート {port}',
    ko: '포트 {port}',
  ),
  '允许局域网': (
    en: 'Allow LAN',
    ja: 'LAN 許可',
    ko: 'LAN 허용',
  ),
  '开机自启': (
    en: 'Launch at Login',
    ja: '自動起動',
    ko: '로그인 시 자동 실행',
  ),
  '读不到脚本：{error}': (
    en: 'Cannot read script: {error}',
    ja: 'スクリプトを読み込めません: {error}',
    ko: '스크립트 읽기 실패: {error}',
  ),
  '收起脚本内容': (
    en: 'Hide Script',
    ja: 'スクリプトを隠す',
    ko: '스크립트 숨기기',
  ),
  '查看脚本内容': (
    en: 'View Script',
    ja: 'スクリプトを表示',
    ko: '스크립트 보기',
  ),
  '只读预览。改完脚本要回自己的编辑器保存，再点「停止服务」「启动服务」才会重跑。': (
    en: 'Read-only preview. Edit in your external editor, then stop & start the service to reload.',
    ja: '読み取り専用プレビューです。外部エディタで編集後、サービスを再起動すると反映されます。',
    ko: '읽기 전용 미리보기입니다. 편집기에서 수정 후 서비스를 중지/시작하면 다시 실행됩니다.',
  ),
  '……（文件较大，只读到前 {kb} KB）': (
    en: '… (file too large, showing first {kb} KB)',
    ja: '…（ファイルが大きいため先頭 {kb} KB のみ表示）',
    ko: '… (파일이 커서 처음 {kb} KB만 표시)',
  ),
  '……（共 {total} 行，只预览前 {shown} 行）': (
    en: '… ({total} lines total, showing first {shown})',
    ja: '…（全 {total} 行中、先頭 {shown} 行のみ表示）',
    ko: '… (총 {total}줄 중 처음 {shown}줄만 미리보기)',
  ),
  '运行中': (
    en: 'Running',
    ja: '実行中',
    ko: '실행 중',
  ),
  '启动中': (
    en: 'Starting',
    ja: '起動中',
    ko: '시작 중',
  ),
  '失败': (
    en: 'Failed',
    ja: '失敗',
    ko: '실패',
  ),
  '退出码 {code}': (
    en: 'Exit {code}',
    ja: '終了コード {code}',
    ko: '종료 코드 {code}',
  ),
  '已停止': (
    en: 'Stopped',
    ja: '停止済',
    ko: '중지됨',
  ),
  '未启动': (
    en: 'Idle',
    ja: '未起動',
    ko: '시작 안 됨',
  ),
  '已复制 {text}': (
    en: 'Copied {text}',
    ja: 'コピーしました: {text}',
    ko: '복사됨: {text}',
  ),
  '留空则存到应用数据目录下的 playlists': (
    en: 'Leave blank to store under app data/playlists',
    ja: '空欄時はアプリデータ配下の playlists に保存されます',
    ko: '비워 두면 앱 데이터 폴더 내 playlists에 저장됩니다',
  ),
  '「索引接入」写出的列表存到这里': (
    en: 'Playlists created by Index Import are saved here',
    ja: '「インデックス取込」で作成されたリストはここに保存されます',
    ko: '"인덱스 가져오기"로 생성된 목록이 여기에 저장됩니다',
  ),
  '留空则存到 {path}': (
    en: 'Leave blank to use {path}',
    ja: '空欄時は {path} に保存',
    ko: '비워 두면 {path}에 저장',
  ),
  '已清空全局请求头': (
    en: 'Global headers cleared',
    ja: 'グローバルヘッダーをクリアしました',
    ko: '전역 헤더가 초기화되었습니다',
  ),
  '已保存 {count} 个全局请求头': (
    en: 'Saved {count} global headers',
    ja: '{count} 件のグローバルヘッダーを保存しました',
    ko: '{count}개의 전역 헤더를 저장했습니다',
  ),
  '开启应用锁': (
    en: 'Enable App Lock',
    ja: 'アプリロックを有効化',
    ko: '앱 잠금 켜기',
  ),
  '输入当前 PIN': (
    en: 'Enter current PIN',
    ja: '現在の PIN を入力',
    ko: '현재 PIN 입력',
  ),
  '应用锁已开启：启动、从后台回来或窗口最小化后都要输入 PIN': (
    en: 'App Lock enabled: PIN required on launch, resume, or unminimize',
    ja: 'アプリロック有効: 起動・復帰・最小化解除時に PIN が必要です',
    ko: '앱 잠금 켜짐: 실행, 복귀 또는 최소화 해제 시 PIN 입력 필요',
  ),
  '修改 PIN': (
    en: 'Change PIN',
    ja: 'PIN を変更',
    ko: 'PIN 변경',
  ),
  '先输入当前 PIN；应用锁与儿童锁共用这一个': (
    en: 'Enter current PIN first (shared by App Lock and Child Lock)',
    ja: '現在の PIN を入力してください（アプリロックとペアレンタルロックで共通）',
    ko: '먼저 현재 PIN을 입력하세요 (앱 잠금과 자녀 보호 잠금 공용)',
  ),
  '设置新的 PIN': (
    en: 'Set New PIN',
    ja: '新しい PIN を設定',
    ko: '새 PIN 설정',
  ),
  'PIN 已更新': (
    en: 'PIN updated',
    ja: 'PIN を更新しました',
    ko: 'PIN이 업데이트되었습니다',
  ),
  'PIN 已更新（应用锁仍未开）': (
    en: 'PIN updated (App Lock remains off)',
    ja: 'PIN を更新しました（アプリロックはオフのまま）',
    ko: 'PIN 업데이트됨 (앱 잠금은 여전히 꺼짐)',
  ),
  '关闭应用锁': (
    en: 'Disable App Lock',
    ja: 'アプリロックを無効化',
    ko: '앱 잠금 끄기',
  ),
  '输入当前 PIN 才能关闭': (
    en: 'Enter current PIN to disable',
    ja: '無効にするには現在の PIN を入力してください',
    ko: '끄려면 현재 PIN을 입력하세요',
  ),
  '应用锁已关闭；儿童锁仍用这个 PIN': (
    en: 'App Lock disabled; Child Lock still uses this PIN',
    ja: 'アプリロックをオフにしました（ペアレンタルロックは引き続きこの PIN を使用）',
    ko: '앱 잠금 꺼짐 (자녀 보호 잠금은 이 PIN 계속 사용)',
  ),
  '应用锁已关闭': (
    en: 'App Lock disabled',
    ja: 'アプリロックをオフにしました',
    ko: '앱 잠금 꺼짐',
  ),
  '把选定的分组从列表、搜索、换台与播放记录里收起，解锁要输 PIN': (
    en: 'Hide selected groups from lists, search, zapping & history; requires PIN to unlock',
    ja: '選択したグループを一覧・検索・選局・履歴から隠し、解除には PIN が必要です',
    ko: '선택한 그룹을 목록, 검색, 채널 전환 및 기록에서 숨기며 해제 시 PIN이 필요합니다',
  ),
  ' 等 {count} 组': (
    en: ' ({count} total)',
    ja: ' など {count} グループ',
    ko: ' 등 {count}개 그룹',
  ),
  '已临时解锁：{names}{rest}；切到后台或重启后重新锁上': (
    en: 'Temporarily unlocked: {names}{rest}; re-locks on background or restart',
    ja: '一時解除中: {names}{rest}（バックグラウンド移行または再起動で再ロック）',
    ko: '임시 해제됨: {names}{rest} (백그라운드 전환 또는 재시작 시 다시 잠김)',
  ),
  '已锁起：{names}{rest}': (
    en: 'Locked: {names}{rest}',
    ja: 'ロック中: {names}{rest}',
    ko: '잠김: {names}{rest}',
  ),
  '设置儿童锁 PIN': (
    en: 'Set Child Lock PIN',
    ja: 'ペアレンタルロック PIN を設定',
    ko: '자녀 보호 PIN 설정',
  ),
  '至少选一个要锁定的分组': (
    en: 'Select at least one group to lock',
    ja: 'ロックするグループを 1 つ以上選択してください',
    ko: '잠글 그룹을 최소 1개 선택하세요',
  ),
  '儿童锁已打开：{count} 个分组已从列表与搜索里收起': (
    en: 'Child Lock enabled: {count} groups hidden from lists and search',
    ja: 'ペアレンタルロック有効: {count} グループを一覧と検索から隠しました',
    ko: '자녀 보호 잠금 켜짐: {count}개 그룹이 목록과 검색에서 숨겨졌습니다',
  ),
  '修改儿童锁分组': (
    en: 'Edit Locked Groups',
    ja: 'ロック対象グループを変更',
    ko: '잠긴 그룹 수정',
  ),
  '输入 PIN 才能改锁定范围': (
    en: 'Enter PIN to edit locked groups',
    ja: 'ロック範囲を変更するには PIN を入力してください',
    ko: '잠금 범위를 수정하려면 PIN을 입력하세요',
  ),
  '至少选一个分组；不想锁了就关掉儿童锁': (
    en: 'Select at least one group, or turn off Child Lock instead',
    ja: '1 つ以上選択してください。不要な場合はペアレンタルロックをオフにしてください',
    ko: '최소 1개 그룹을 선택하거나 자녀 보호 잠금을 끄세요',
  ),
  '儿童锁已改锁 {count} 个分组': (
    en: 'Child Lock updated: {count} groups locked',
    ja: 'ロック対象を {count} グループに更新しました',
    ko: '자녀 보호 잠금 업데이트: {count}개 그룹 잠김',
  ),
  '关闭儿童锁': (
    en: 'Disable Child Lock',
    ja: 'ペアレンタルロックを無効化',
    ko: '자녀 보호 잠금 끄기',
  ),
  '输入 PIN 才能关闭': (
    en: 'Enter PIN to disable',
    ja: 'オフにするには PIN を入力してください',
    ko: '끄려면 PIN을 입력하세요',
  ),
  '儿童锁已关闭，所有分组回到列表': (
    en: 'Child Lock disabled; all groups restored',
    ja: 'ペアレンタルロックをオフにし、すべてのグループを表示しました',
    ko: '자녀 보호 잠금이 꺼졌으며 모든 그룹이 복원되었습니다',
  ),
  '临时解锁分组': (
    en: 'Temporarily Unlock Groups',
    ja: 'グループを一時解除',
    ko: '그룹 임시 잠금 해제',
  ),
  '解锁后本次前台会话可见；切到后台会重新锁上': (
    en: 'Visible for this foreground session; re-locks when backgrounded',
    ja: 'このセッション中のみ表示され、バックグラウンド移行で再ロックされます',
    ko: '현재 포그라운드 세션 동안 표시되며 백그라운드로 전환하면 다시 잠깁니다',
  ),
  '分组已临时解锁；切到后台或重启后会重新锁上': (
    en: 'Groups temporarily unlocked; will re-lock on background or restart',
    ja: 'グループを一時解除しました（バックグラウンド移行・再起動で再ロック）',
    ko: '그룹이 임시 해제되었습니다 (백그라운드 전환 또는 재시작 시 다시 잠김)',
  ),
  '选择要锁定的分组': (
    en: 'Select Groups to Lock',
    ja: 'ロックするグループを選択',
    ko: '잠글 그룹 선택',
  ),
  '还没有频道分组；先接入一个源': (
    en: 'No channel groups yet; add a source first',
    ja: 'グループがありません。先にソースを追加してください',
    ko: '채널 그룹이 없습니다. 먼저 소스를 추가하세요',
  ),
  '没有写分组的频道': (
    en: 'Channels without a group',
    ja: 'グループ未指定のチャンネル',
    ko: '그룹이 지정되지 않은 채널',
  ),
  '订阅里的分组名：{group}': (
    en: 'Playlist group: {group}',
    ja: 'ソース内のグループ名: {group}',
    ko: '재생목록 그룹명: {group}',
  ),
  '已添加节目单地址 {url}': (
    en: 'Added EPG URL {url}',
    ja: '番組表 URL を追加しました: {url}',
    ko: '편성표 주소 추가됨: {url}',
  ),
  '全局请求头': (
    en: 'Global Headers',
    ja: 'グローバルヘッダー',
    ko: '전역 헤더',
  ),
  '拉列表、抓节目单、实时预览和播放都会带上；源级与频道级的同名请求头优先级更高。': (
    en: 'Sent with playlist fetches, EPG, previews, and playback. Per-source and per-channel headers take precedence.',
    ja: 'リスト取得、EPG、プレビュー、再生時に送信されます。ソース・チャンネル固有のヘッダーが優先されます。',
    ko: '목록 가져오기, 편성표, 미리보기 및 재생 시 함께 전송됩니다. 소스 및 채널별 헤더가 우선합니다.',
  ),
  '不少转播流只认特定 UA，没有 UA 会一直返回 403': (
    en: 'Many relay streams require a specific User-Agent or return 403',
    ja: '多くの配信は特定の UA がないと 403 を返します',
    ko: '많은 중계 스트림은 특정 UA가 없으면 403 오류를 반환합니다',
  ),
  '其余请求头': (
    en: 'Additional Headers',
    ja: 'その他のヘッダー',
    ko: '기타 헤더',
  ),
  '每行一条「名称: 值」，也接受「名称=值」': (
    en: 'One per line: "Name: Value" or "Name=Value"',
    ja: '1 行に 1 つ「Name: Value」または「Name=Value」形式で入力',
    ko: '한 줄에 하나씩 "이름: 값" 또는 "이름=값" 형식으로 입력',
  ),
  '填入常见 UA': (
    en: 'Fill Common UA',
    ja: '一般的な UA を入力',
    ko: '일반 UA 채우기',
  ),
  '外观': (
    en: 'Appearance',
    ja: '外観',
    ko: '화면 및 테마',
  ),
  '「配色模式」决定明暗，「视觉基调」决定形状与背景。': (
    en: 'Theme Mode controls light/dark; Visual Style controls shapes and backdrop.',
    ja: '「カラーモード」で明暗、「ビジュアルスタイル」で形状と背景を設定します。',
    ko: '"색상 모드"는 밝기, "시각 스타일"은 모양과 배경을 결정합니다.',
  ),
  '配色模式': (
    en: 'Theme Mode',
    ja: 'カラーモード',
    ko: '색상 모드',
  ),
  '跟随系统': (
    en: 'System',
    ja: 'システム',
    ko: '시스템 설정',
  ),
  '明亮': (
    en: 'Light',
    ja: 'ライト',
    ko: '라이트',
  ),
  '暗色': (
    en: 'Dark',
    ja: 'ダーク',
    ko: '다크',
  ),
  '视觉基调': (
    en: 'Visual Style',
    ja: 'ビジュアルスタイル',
    ko: '시각 스타일',
  ),
  '央视频': (
    en: 'CCTV Style',
    ja: 'CCTV 風',
    ko: 'CCTV 스타일',
  ),
  '影音渐变': (
    en: 'Cinema Gradient',
    ja: 'シネマグラデ',
    ko: '시네마 그라데이션',
  ),
  '央视频基调用央视红、纸白/炭黑平面卡与小圆角，强调色固定为央视红，不跟系统设置。': (
    en: 'Uses CCTV Red, crisp flat cards, and small corners with a fixed red accent.',
    ja: 'CCTV レッドとフラットカード・小角丸を採用（アクセント色は赤固定）。',
    ko: 'CCTV 레드와 플랫 카드, 작은 둥근 모서리를 사용하며 강조색은 빨간색으로 고정됩니다.',
  ),
  '影音渐变用蓝紫壁纸与大圆角卡片，强调色固定，不跟系统设置。': (
    en: 'Uses blue-violet backdrop and large rounded cards with a fixed accent.',
    ja: '青紫のグラデーション背景と大きめの角丸カード（アクセント固定）。',
    ko: '청보라 배경과 큰 둥근 모서리 카드를 사용하며 강조색이 고정됩니다.',
  ),
  'Fluent 2 沿用 WinUI 的小圆角与紧凑间距，强调色取自 Windows 系统设置。': (
    en: 'Follows WinUI 2 geometry and spacing, syncing accent color with Windows.',
    ja: 'WinUI の小角丸とコンパクトな余白を採用し、Windows のアクセント色に追従します。',
    ko: 'WinUI의 작은 둥근 모서리와 조밀한 간격을 따르며 Windows 강조색을 사용합니다.',
  ),
  '面材质': (
    en: 'Surface Material',
    ja: 'サーフェス材質',
    ko: '표면 재질',
  ),
  'Mica 通透': (
    en: 'Mica',
    ja: 'Mica 透過',
    ko: 'Mica 반투명',
  ),
  '实心': (
    en: 'Solid',
    ja: 'ソリッド',
    ko: '단색',
  ),
  '央视频基调固定为实心纸卡：侧栏、画布与卡片都不做半透明。': (
    en: 'CCTV Style always uses opaque solid surfaces for sidebar, canvas, and cards.',
    ja: 'CCTV スタイルではサイドバー・背景・カードすべて不透明ソリッド固定です。',
    ko: 'CCTV 스타일은 사이드바, 캔버스, 카드 모두 불투명 단색으로 고정됩니다.',
  ),
  'Mica 把侧栏与卡片压成半透明，让底下的壁纸渐变透上来；实心把每块面压成整块颜色。': (
    en: 'Mica makes panels translucent over the backdrop gradient; Solid uses opaque fills.',
    ja: 'Mica はサイドバーやカードを半透明にし、ソリッドは不透明な単色で描画します。',
    ko: 'Mica는 패널을 반투명하게 하여 배경이 비치게 하고, 단색은 불투명하게 채웁니다.',
  ),
  '紧凑布局': (
    en: 'Compact Layout',
    ja: 'コンパクト表示',
    ko: '조밀한 레이아웃',
  ),
  '行高与间距收紧，一屏容纳更多频道': (
    en: 'Tighter row height and spacing to fit more channels on screen',
    ja: '行の高さと余白を詰め、1 画面により多くのチャンネルを表示します',
    ko: '행 높이와 간격을 줄여 한 화면에 더 많은 채널을 표시합니다',
  ),
  '关掉后侧栏只留一列图标，悬停显示名称': (
    en: 'When off, sidebar collapses to an icon rail with hover labels',
    ja: 'オフにするとサイドバーがアイコン列に折りたたまれます',
    ko: '끄면 사이드바가 아이콘 열로 접히며 마우스를 올리면 이름이 표시됩니다',
  ),
  '系统': (
    en: 'System',
    ja: 'システム',
    ko: '시스템',
  ),
  '登录启动项由系统自己保管：Windows 记在注册表当前用户的 Run 键里，Linux 记在 ~/.config/autostart 里。在系统的启动管理界面里改掉，这里的开关会跟着变。': (
    en: 'Managed by the OS (Windows Run registry key or ~/.config/autostart on Linux).',
    ja: 'OS 側で管理されます（Windows レジストリ Run / Linux ~/.config/autostart）。',
    ko: 'OS에서 관리됩니다 (Windows 레지스트리 Run 또는 Linux ~/.config/autostart).',
  ),
  '登录系统后自动启动 StreamTV': (
    en: 'Launch StreamTV automatically on login',
    ja: 'ログイン時に StreamTV を自動起動します',
    ko: '로그인 시 StreamTV 자동 실행',
  ),
  '登录系统时不自动启动': (
    en: 'Do not launch automatically on login',
    ja: 'ログイン時に自動起動しません',
    ko: '로그인 시 자동 실행 안 함',
  ),
  '安全': (
    en: 'Security',
    ja: 'セキュリティ',
    ko: '보안',
  ),
  '应用锁在启动、从后台回来或窗口最小化后要求输入 PIN；儿童锁把选定分组从频道列表、搜索与换台里收起，解锁同样要输 PIN。两者共用同一个 PIN。': (
    en: 'App Lock requires a PIN on launch/resume; Child Lock hides selected groups from lists & search. Both share one PIN.',
    ja: 'アプリロックは起動・復帰時に PIN を要求し、ペアレンタルロックは選択グループを一覧・検索から隠します（共通 PIN）。',
    ko: '앱 잠금은 실행/복귀 시 PIN을 요구하며, 자녀 보호 잠금은 선택한 그룹을 목록 및 검색에서 숨깁니다 (공용 PIN).',
  ),
  '应用锁': (
    en: 'App Lock',
    ja: 'アプリロック',
    ko: '앱 잠금',
  ),
  '已开启：启动、从后台回来或窗口最小化后都要输入 PIN': (
    en: 'Enabled: PIN required on launch, resume, or unminimize',
    ja: '有効: 起動・復帰・最小化解除時に PIN が必要です',
    ko: '켜짐: 실행, 복귀 또는 최소화 해제 시 PIN 입력 필요',
  ),
  '已设 PIN：开启时输入现有 PIN；启动、从后台回来或窗口最小化后都要输入': (
    en: 'PIN set: enter existing PIN to enable',
    ja: 'PIN 設定済み: 有効化時に現在の PIN を入力してください',
    ko: 'PIN 설정됨: 켜려면 기존 PIN을 입력하세요',
  ),
  '开启前先设一个 4–6 位数字 PIN；只存在本机，配置备份里没有': (
    en: 'Set a 4–6 digit PIN first; stored locally only (excluded from backups)',
    ja: '先に 4〜6 桁の PIN を設定してください（ローカルのみ保存）',
    ko: '먼저 4–6자리 PIN을 설정하세요 (로컬에만 저장되며 백업 제외)',
  ),
  '儿童锁': (
    en: 'Child Lock',
    ja: 'ペアレンタルロック',
    ko: '자녀 보호 잠금',
  ),
  '锁定范围': (
    en: 'Locked Groups',
    ja: 'ロック対象',
    ko: '잠금 범위',
  ),
  '临时解锁': (
    en: 'Temporary Unlock',
    ja: '一時解除',
    ko: '임시 잠금 해제',
  ),
  '直播地址背后的脚本常有几秒钟的抖动，重连先把同一地址退避重试几次。': (
    en: 'Live stream backends may hiccup briefly; auto-reconnect retries the same URL with backoff.',
    ja: 'ライブ配信は一時的な途切れが起きやすいため、同じ URL に数回自動再接続を試みます。',
    ko: '실시간 스트림 백엔드는 잠시 끊길 수 있으므로 동일 주소에 백오프 재시도를 수행합니다.',
  ),
  '打不开时自动重连': (
    en: 'Auto-Reconnect on Failure',
    ja: '失敗時に自動再接続',
    ko: '실패 시 자동 재연결',
  ),
  '最多重试 3 次，仍失败才报错并列出其他源的同名台供换源': (
    en: 'Retries up to 3 times before reporting error and listing alternate routes',
    ja: '最大 3 回再試行し、失敗時はエラー表示と代替ソース候補を提示します',
    ko: '최대 3회 재시도 후 실패 시 오류를 표시하고 다른 동일 채널 소스를 나열합니다',
  ),
  '失败立刻报错，由播放页的「重试」按钮手动重来': (
    en: 'Report error immediately; retry manually from the player',
    ja: '即座にエラーを表示し、プレーヤーの「再試行」で手動再接続します',
    ko: '즉시 오류를 표시하고 플레이어의 "다시 시도" 버튼으로 수동 재시도합니다',
  ),
  '订阅检测': (
    en: 'Source Health Check',
    ja: 'ソース自動チェック',
    ko: '소스 상태 확인',
  ),
  '启动后取一遍每个订阅地址，看还能不能解析出频道，结论写在「源」页的卡片上。': (
    en: 'Checks each playlist URL on startup and shows status on source cards.',
    ja: '起動時に各ソース URL の疎通を確認し、ソースカードに結果を表示します。',
    ko: '시작 시 각 구독 주소를 확인하고 소스 카드에 상태를 표시합니다.',
  ),
  '启动后自动检测源': (
    en: 'Check Sources on Startup',
    ja: '起動時にソースを自動チェック',
    ko: '시작 시 소스 자동 확인',
  ),
  '只取列表本身判可达，不重建频道表；本机 .py/.php 脚本源不会被自动执行': (
    en: 'Checks reachability only without rebuilding channels; local .py/.php scripts are not auto-run',
    ja: '到達性のみ確認しチャンネル表は再構築しません（ローカルスクリプトは自動実行しません）',
    ko: '도달 가능 여부만 확인하며 채널 표를 재구축하지 않습니다 (로컬 스크립트는 자동 실행 안 함)',
  ),
  '不自动取；可在「源」页点「检测失效」手动查一遍': (
    en: 'Disabled; use "Check Health" in Sources to run manually',
    ja: '自動チェックしない（「ソース」タブから手動で実行できます）',
    ko: '자동 확인 안 함 ("소스" 탭에서 수동으로 확인 가능)',
  ),
  '源列表存放': (
    en: 'Playlist Storage',
    ja: 'リスト保存先',
    ko: '재생목록 저장 위치',
  ),
  '「索引接入」勾出来的台会写成一份 .m3u，按普通订阅源接进来。这些列表默认放在应用数据目录；填一个自己的文件夹，换台机器或换播放器接手时都找得到。改目录时已经接入的列表会连文件一起搬过去，源地址跟着改。': (
    en: 'Channels imported via Index Search are saved as .m3u files. Set a custom folder to easily back up or share across players; existing files migrate automatically.',
    ja: '「インデックス取込」で作成した .m3u ファイルの保存先です。任意のフォルダを指定すると既存ファイルも自動で移動されます。',
    ko: '"인덱스 가져오기"로 저장한 .m3u 파일의 위치입니다. 사용자 지정 폴더를 입력하면 기존 파일도 함께 이동됩니다.',
  ),
  '保存目录': (
    en: 'Storage Directory',
    ja: '保存先フォルダ',
    ko: '저장 폴더',
  ),
  '留空使用默认目录': (
    en: 'Leave blank for default',
    ja: '空欄で既定フォルダを使用',
    ko: '비워 두면 기본 폴더 사용',
  ),
  '已保存，{count} 份索引列表已搬到{where}': (
    en: 'Saved; moved {count} index playlists to {where}',
    ja: '保存しました。{count} 件のリストを {where} に移動しました',
    ko: '저장됨: {count}개 인덱스 목록을 {where}(으)로 이동했습니다',
  ),
  '默认目录': (
    en: 'default directory',
    ja: '既定フォルダ',
    ko: '기본 폴더',
  ),
  '已保存，改用默认目录': (
    en: 'Saved; switched to default directory',
    ja: '保存しました（既定フォルダを使用）',
    ko: '저장됨 (기본 폴더 사용)',
  ),
  '已保存，{where}': (
    en: 'Saved: {where}',
    ja: '保存しました: {where}',
    ko: '저장됨: {where}',
  ),
  '打开目录': (
    en: 'Open Folder',
    ja: 'フォルダを開く',
    ko: '폴더 열기',
  ),
  '节目单地址': (
    en: 'EPG Sources',
    ja: '番組表 URL',
    ko: '편성표 주소',
  ),
  '手工登记的 XMLTV（.xml / .xml.gz）地址。抓取节目单时会和源里声明的 x-tvg-url 一起取，每条地址的最近结果记在这里，坏了能直接看到原因。': (
    en: 'Custom XMLTV (.xml / .xml.gz) URLs fetched alongside x-tvg-url headers from playlists, with per-URL status.',
    ja: '手動登録した XMLTV（.xml / .xml.gz）URL です。ソース内の x-tvg-url と合わせて取得され、結果がここに記録されます。',
    ko: '직접 등록한 XMLTV (.xml / .xml.gz) 주소입니다. 소스의 x-tvg-url과 함께 가져오며 최근 결과가 여기에 기록됩니다.',
  ),
  '还没有手工地址。只靠源里的 x-tvg-url 也可以，不必非要加。': (
    en: 'No custom EPG URLs added. Playlist x-tvg-url headers work automatically.',
    ja: '手動 URL はまだありません。ソース内の x-tvg-url のみでも利用できます。',
    ko: '수동 주소가 아직 없습니다. 소스의 x-tvg-url만으로도 동작합니다.',
  ),
  '添加地址': (
    en: 'Add EPG URL',
    ja: 'URL を追加',
    ko: '주소 추가',
  ),
  '抓到 {count} 条节目': (
    en: 'Fetched {count} programmes',
    ja: '{count} 件の番組を取得しました',
    ko: '{count}개 프로그램 가져옴',
  ),
  '一键抓取': (
    en: 'Fetch Now',
    ja: '今すぐ取得',
    ko: '지금 가져오기',
  ),
  '本地脚本订阅': (
    en: 'Local Script Sources',
    ja: 'ローカルスクリプト環境',
    ko: '로컬 스크립트 구독',
  ),
  '地址指向本机 .py / .php 时，由本机解释器执行并把输出当列表解析。': (
    en: 'When a source points to a local .py / .php file, it is executed locally and its stdout parsed as M3U.',
    ja: 'ローカルの .py / .php ファイルを指定すると、端末のインタプリタで実行し出力をプレイリストとして読み込みます。',
    ko: '주소가 로컬 .py / .php 파일을 가리키면 로컬 인터프리터로 실행해 출력을 목록으로 파싱합니다.',
  ),
  '{key}：未找到解释器': (
    en: '{key}: interpreter not found',
    ja: '{key}: インタプリタが見つかりません',
    ko: '{key}: 인터프리터를 찾을 수 없음',
  ),
  '当前平台只支持 http(s) 订阅地址。': (
    en: 'Only http(s) playlist URLs are supported on this platform.',
    ja: 'このプラットフォームでは http(s) URL のみ対応しています。',
    ko: '현재 플랫폼에서는 http(s) 구독 주소만 지원합니다.',
  ),
  '备份与迁移': (
    en: 'Backup & Restore',
    ja: 'バックアップと移行',
    ko: '백업 및 복원',
  ),
  '把配置写成一个 JSON 文件，重装或换机器时一次导回来。导回来的只有配置：频道要重新刷新订阅才会出现。': (
    en: 'Export settings, sources, and EPG URLs to a JSON file. Refresh sources after importing to restore channels.',
    ja: '設定を JSON ファイルに書き出して別の端末へ移行できます。インポート後にソースを更新するとチャンネルが復元されます。',
    ko: '설정을 JSON 파일로 내보내 재설치 또는 기기 변경 시 복원합니다. 가져온 후 소스를 새로고침하면 채널이 나타납니다.',
  ),
  '央视频基调的强调色固定为央视红 {hex}；把「视觉基调」切到 Fluent 2 才能挑颜色。': (
    en: 'Accent is fixed to CCTV Red ({hex}) in CCTV Style; switch Visual Style to Fluent 2 to customize.',
    ja: 'CCTV スタイルではアクセント色が赤（{hex}）固定です。変更するには Fluent 2 に切り替えてください。',
    ko: 'CCTV 스타일은 강조색이 CCTV 레드({hex})로 고정됩니다. 색상을 고르려면 시각 스타일을 Fluent 2로 바꾸세요.',
  ),
  '影音渐变的强调色固定为 {hex}；把「视觉基调」切到 Fluent 2 才能挑颜色。': (
    en: 'Accent is fixed to {hex} in Cinema Gradient; switch Visual Style to Fluent 2 to customize.',
    ja: 'シネマグラデではアクセント色が {hex} 固定です。変更するには Fluent 2 に切り替えてください。',
    ko: '시네마 그라데이션은 강조색이 {hex}로 고정됩니다. 색상을 고르려면 시각 스타일을 Fluent 2로 바꾸세요.',
  ),
  '当前跟随系统：{hex}。': (
    en: 'Following system: {hex}. ',
    ja: 'システムに追従中: {hex}。',
    ko: '현재 시스템 설정 따름: {hex}. ',
  ),
  '在系统「设置 → 个性化 → 颜色」里改，重启本应用生效。': (
    en: 'Change in Windows Settings → Personalization → Colors, then restart.',
    ja: 'Windows の「設定 → 個人用設定 → 色」で変更後、再起動すると反映されます。',
    ko: 'Windows "설정 → 개인 설정 → 색"에서 변경 후 앱을 다시 시작하면 적용됩니다.',
  ),
  '本平台不读系统强调色，用的是内置蓝。': (
    en: 'System accent not available on this platform; using built-in blue.',
    ja: 'このプラットフォームでは内蔵の青を使用します。',
    ko: '이 플랫폼에서는 시스템 강조색을 읽지 않고 기본 파란색을 사용합니다.',
  ),
  '已固定为 {hex}；点第一颗圆点改回跟随系统。': (
    en: 'Pinned to {hex}; tap the first dot to follow system.',
    ja: '{hex} に固定中。最初の丸をタップするとシステム追従に戻ります。',
    ko: '{hex}(으)로 고정됨. 첫 번째 원을 누르면 시스템 설정 따름으로 돌아갑니다.',
  ),
  '强调色': (
    en: 'Accent Color',
    ja: 'アクセント色',
    ko: '강조색',
  ),
  '跟随系统强调色': (
    en: 'Follow system accent',
    ja: 'システムアクセントに追従',
    ko: '시스템 강조색 따름',
  ),
  '固定用 {hex}': (
    en: 'Use {hex}',
    ja: '{hex} を使用',
    ko: '{hex} 사용',
  ),
  '上次抓取失败：{error}': (
    en: 'Last fetch failed: {error}',
    ja: '前回取得失敗: {error}',
    ko: '최근 가져오기 실패: {error}',
  ),
  '还没抓过': (
    en: 'Not fetched yet',
    ja: '未取得',
    ko: '아직 가져오지 않음',
  ),
  '上次抓取 {time}': (
    en: 'Last fetched {time}',
    ja: '前回取得: {time}',
    ko: '최근 가져옴: {time}',
  ),
  '修改': (
    en: 'Edit',
    ja: '編集',
    ko: '수정',
  ),
  '删除': (
    en: 'Delete',
    ja: '削除',
    ko: '삭제',
  ),
  '添加节目单地址': (
    en: 'Add EPG URL',
    ja: '番組表 URL を追加',
    ko: '편성표 주소 추가',
  ),
  '修改节目单地址': (
    en: 'Edit EPG URL',
    ja: '番組表 URL を編集',
    ko: '편성표 주소 수정',
  ),
  'XMLTV 地址': (
    en: 'XMLTV URL',
    ja: 'XMLTV URL',
    ko: 'XMLTV 주소',
  ),
  '支持 .xml 与 .xml.gz，抓取时会带上全局请求头': (
    en: 'Supports .xml and .xml.gz; global headers are sent automatically',
    ja: '.xml と .xml.gz に対応（グローバルヘッダーを自動付与）',
    ko: '.xml 및 .xml.gz 지원, 가져올 때 전역 헤더가 포함됩니다',
  ),
  '名称（可选）': (
    en: 'Name (optional)',
    ja: '名前（任意）',
    ko: '이름 (선택 사항)',
  ),
  '当前没有全局请求头': (
    en: 'No global headers configured',
    ja: 'グローバルヘッダーなし',
    ko: '설정된 전역 헤더 없음',
  ),
  '生效中的请求头': (
    en: 'Active Global Headers',
    ja: '有効なヘッダー',
    ko: '적용 중인 전역 헤더',
  ),
  '保存后将生效（与当前不同）': (
    en: 'Pending changes (click Save to apply)',
    ja: '保存後に反映されます（変更あり）',
    ko: '저장 후 적용됨 (현재와 다름)',
  ),
  '添加源': (
    en: 'Add Source',
    ja: 'ソース追加',
    ko: '소스 추가',
  ),
  '按台名搜源': (
    en: 'Index Search',
    ja: 'チャンネル名で検索',
    ko: '인덱스 검색',
  ),
  '全部刷新': (
    en: 'Refresh All',
    ja: 'すべて更新',
    ko: '모두 새로고침',
  ),
  '抓节目单': (
    en: 'Fetch EPG',
    ja: '番組表取得',
    ko: '편성표 가져오기',
  ),
  '停止检测 {checked}/{total}': (
    en: 'Stop ({checked}/{total})',
    ja: 'チェック停止 {checked}/{total}',
    ko: '확인 중지 {checked}/{total}',
  ),
  '检测失效': (
    en: 'Check Health',
    ja: '死活チェック',
    ko: '상태 확인',
  ),
  '{count} 个频道': (
    en: '{count} channels',
    ja: '{count} チャンネル',
    ko: '{count}개 채널',
  ),
  ' · {count} 个请求头': (
    en: ' · {count} headers',
    ja: ' · {count} ヘッダー',
    ko: ' · 헤더 {count}개',
  ),
  '只检测这一源': (
    en: 'Check this source',
    ja: 'このソースのみチェック',
    ko: '이 소스만 확인',
  ),
  '拉取频道': (
    en: 'Refresh channels',
    ja: 'チャンネルを取得',
    ko: '채널 새로고침',
  ),
  '编辑': (
    en: 'Edit',
    ja: '編集',
    ko: '편집',
  ),
  '「{label}」共 {count} 个频道': (
    en: '"{label}": {count} channels',
    ja: '「{label}」計 {count} チャンネル',
    ko: '"{label}" 총 {count}개 채널',
  ),
  '「{label}」正常，{count} 个频道': (
    en: '"{label}" OK · {count} channels',
    ja: '「{label}」正常 · {count} チャンネル',
    ko: '"{label}" 정상 · {count}개 채널',
  ),
  '「{label}」检测未通过：{error}': (
    en: '"{label}" failed: {error}',
    ja: '「{label}」チェック失敗: {error}',
    ko: '"{label}" 확인 실패: {error}',
  ),
  '原因未知': (
    en: 'Unknown error',
    ja: '原因不明',
    ko: '알 수 없는 오류',
  ),
  '删除这个源？': (
    en: 'Delete this source?',
    ja: 'このソースを削除しますか？',
    ko: '이 소스를 삭제할까요?',
  ),
  '未命名': (
    en: 'Untitled',
    ja: '名称未設定',
    ko: '이름 없음',
  ),
  '它的频道与收藏记录会一并清掉。': (
    en: 'Its channels and favorites will also be removed.',
    ja: '関連するチャンネルとお気に入りも削除されます。',
    ko: '해당 소스의 채널과 즐겨찾기 기록도 함께 삭제됩니다.',
  ),
  '检测通过 · {count} 个频道{checked}': (
    en: 'OK · {count} channels{checked}',
    ja: '正常 · {count} チャンネル{checked}',
    ko: '통과 · {count}개 채널{checked}',
  ),
  '失效：{error}{checked}': (
    en: 'Failed: {error}{checked}',
    ja: '無効: {error}{checked}',
    ko: '실패: {error}{checked}',
  ),
  '未知原因': (
    en: 'Unknown error',
    ja: '原因不明',
    ko: '알 수 없는 이유',
  ),
  '停用': (
    en: 'Disable',
    ja: '無効化',
    ko: '비활성화',
  ),
  '还没有抓过节目单：源里带 x-tvg-url 时点上面的「抓节目单」。': (
    en: 'No EPG fetched yet: click "Fetch EPG" above if your sources include x-tvg-url.',
    ja: '番組表はまだ取得されていません。ソースに x-tvg-url がある場合は上の「番組表取得」を押してください。',
    ko: '아직 편성표를 가져오지 않았습니다. 소스에 x-tvg-url이 있다면 위 "편성표 가져오기"를 누르세요.',
  ),
  '节目单抓取于 {time}，共 {count} 条。': (
    en: 'EPG fetched at {time} · {count} programmes.',
    ja: '番組表取得: {time}（計 {count} 件）',
    ko: '편성표 가져옴: {time} · 총 {count}개',
  ),
  '粘贴一个 m3u/m3u8 列表地址，也可以选本地的列表文件、.py/.php 脚本，\n或者直接从带二维码、带说明截图的图片里导入。': (
    en: 'Paste an m3u/m3u8 URL, pick a local playlist or .py/.php script,\nor import from a QR code / screenshot.',
    ja: 'm3u/m3u8 URL を貼り付けるか、ローカルファイル・.py/.php スクリプト、\nまたは QR コード・スクリーンショットから取り込めます。',
    ko: 'm3u/m3u8 주소를 붙여넣거나 로컬 목록, .py/.php 스크립트,\n또는 QR 코드나 스크린샷 이미지에서 가져올 수 있습니다.',
  ),
  '这个文件没有本地路径，手机上的内容提供者文件不能直接执行。': (
    en: 'No local path; Android content-provider files cannot be executed directly.',
    ja: 'ローカルパスがないため、このファイルは直接実行できません。',
    ko: '로컬 경로가 없어 모바일 콘텐츠 제공자 파일은 직접 실행할 수 없습니다.',
  ),
  '用「{via}」识别到 {urls} 个地址、{headers} 个请求头，识别可能有错，请核对。': (
    en: 'Detected {urls} URL(s) and {headers} header(s) via {via}. Please verify before saving.',
    ja: '「{via}」で {urls} 件の URL と {headers} 件のヘッダーを認識しました。内容を確認してください。',
    ko: '"{via}"(으)로 주소 {urls}개, 헤더 {headers}개를 인식했습니다. 오인식이 있을 수 있으니 확인하세요.',
  ),
  '请先填列表地址': (
    en: 'Enter a playlist URL first',
    ja: '先にリスト URL を入力してください',
    ko: '먼저 목록 주소를 입력하세요',
  ),
  '没取到名字：{reason}': (
    en: 'Could not detect name: {reason}',
    ja: '名前を取得できませんでした: {reason}',
    ko: '이름을 가져오지 못함: {reason}',
  ),
  '这个地址读不出播放列表': (
    en: 'Could not parse playlist from this URL',
    ja: 'この URL からプレイリストを読み込めませんでした',
    ko: '이 주소에서 재생목록을 읽을 수 없습니다',
  ),
  '已取到名字：{name}': (
    en: 'Detected name: {name}',
    ja: '名前を取得しました: {name}',
    ko: '이름을 가져왔습니다: {name}',
  ),
  '已加入「{label}」，但没拉到频道：{reason}': (
    en: 'Added "{label}", but no channels loaded: {reason}',
    ja: '「{label}」を追加しましたがチャンネルを取得できませんでした: {reason}',
    ko: '"{label}" 추가됨, 하지만 채널을 불러오지 못함: {reason}',
  ),
  '已加入「{label}」：{count} 个频道；这个源没声明节目单地址，可在「节目单」页手动添加': (
    en: 'Added "{label}": {count} channels (no EPG URL declared; add manually in Settings)',
    ja: '「{label}」を追加: {count} チャンネル（EPG URL 未指定）',
    ko: '"{label}" 추가됨: {count}개 채널 (편성표 주소 없음, 설정에서 수동 추가 가능)',
  ),
  '已加入「{label}」：{count} 个频道，节目单 {programmes} 条': (
    en: 'Added "{label}": {count} channels, {programmes} EPG programmes',
    ja: '「{label}」を追加: {count} チャンネル、番組表 {programmes} 件',
    ko: '"{label}" 추가됨: {count}개 채널, 편성표 {programmes}개',
  ),
  '这个脚本怎么跑？': (
    en: 'How should this script run?',
    ja: 'このスクリプトの実行方法',
    ko: '이 스크립트를 어떻게 실행할까요?',
  ),
  '检测到 {name} 自己启动了一个 HTTP 服务（不会跑完退出）。\n\n「常驻服务」：应用把它当后台服务启动，起来后订阅它输出的播放列表，界面会显示运行时长、端口和局域网地址。\n\n「一次性执行」：每拉一次列表就跑一遍，等它输出结束；服务型脚本这样跑会超时失败。': (
    en: '{name} appears to start its own HTTP server.\n\n"Background Service": runs persistently in the background and subscribes to its output URL.\n\n"One-shot": runs per refresh and waits for exit (server scripts will time out).',
    ja: '{name} は独自の HTTP サーバーを起動するスクリプトです。\n\n「常駐サービス」: バックグラウンドで起動し出力 URL を購読します。\n\n「1 回実行」: 更新のたびに実行して終了を待ちます（サーバー型はタイムアウトします）。',
    ko: '{name}이(가) 자체 HTTP 서버를 실행하는 것으로 감지되었습니다.\n\n"상주 서비스": 백그라운드 서비스로 실행하고 출력 주소를 구독합니다.\n\n"일회성 실행": 새로고침마다 실행 후 종료를 기다립니다 (서버형 스크립트는 시간 초과됨).',
  ),
  '仍要一次性执行': (
    en: 'Run One-shot Anyway',
    ja: '1 回実行する',
    ko: '일회성으로 실행',
  ),
  '登记为常驻服务': (
    en: 'Register as Service',
    ja: '常駐サービスとして登録',
    ko: '상주 서비스로 등록',
  ),
  '登记失败': (
    en: 'Registration failed',
    ja: '登録に失敗しました',
    ko: '등록 실패',
  ),
  '已登记到「本机脚本服务」：{label}。点它的「启动」，起来后订阅它输出的播放列表即可。': (
    en: 'Registered "{label}" under Local Script Services. Click Start, then subscribe to its playlist URL.',
    ja: '「ローカルスクリプトサービス」に {label} を登録しました。「開始」後にリストを購読できます。',
    ko: '"로컬 스크립트 서비스"에 {label}이(가) 등록되었습니다. 시작을 누른 뒤 출력 목록을 구독하세요.',
  ),
  '要执行本机脚本吗？': (
    en: 'Execute local script?',
    ja: 'ローカルスクリプトを実行しますか？',
    ko: '로컬 스크립트를 실행할까요?',
  ),
  '地址\n{path}\n\n拉取时会用本机 {kind} 解释器执行它，再把输出当播放列表解析。脚本能读你机器上的文件，请只在来源可信时继续。': (
    en: 'Path\n{path}\n\nRuns via your local {kind} interpreter on refresh. Only continue if you trust this script.',
    ja: 'パス\n{path}\n\n更新時にローカルの {kind} インタプリタで実行します。信頼できるスクリプトのみ続行してください。',
    ko: '경로\n{path}\n\n새로고침 시 로컬 {kind} 인터프리터로 실행합니다. 신뢰할 수 있는 출처인 경우에만 계속하세요.',
  ),
  '执行并拉取': (
    en: 'Execute & Fetch',
    ja: '実行して取得',
    ko: '실행 및 가져오기',
  ),
  '编辑源': (
    en: 'Edit Source',
    ja: 'ソースを編集',
    ko: '소스 편집',
  ),
  '列表地址': (
    en: 'Playlist URL',
    ja: 'プレイリスト URL',
    ko: '재생목록 주소',
  ),
  '编辑时不可改地址：频道按地址归属': (
    en: 'URL cannot be changed when editing',
    ja: '編集時は URL を変更できません',
    ko: '편집 시에는 주소를 변경할 수 없습니다',
  ),
  '也可以填本机 .m3u / .py / .php 文件路径': (
    en: 'Or enter a local .m3u / .py / .php file path',
    ja: 'ローカルの .m3u / .py / .php ファイルパスも指定できます',
    ko: '로컬 .m3u / .py / .php 파일 경로도 입력할 수 있습니다',
  ),
  '选本地文件或脚本': (
    en: 'Pick File / Script',
    ja: 'ローカルファイル選択',
    ko: '로컬 파일/스크립트 선택',
  ),
  '识别中…': (
    en: 'Recognizing…',
    ja: '認識中…',
    ko: '인식 중…',
  ),
  '从图片导入': (
    en: 'Import from Image',
    ja: '画像から取込',
    ko: '이미지에서 가져오기',
  ),
  '保存后会在本机执行这个脚本取列表；如果它自己起 HTTP 服务，保存时会先问你要不要改成常驻服务。': (
    en: 'This script will run locally on save; if it starts an HTTP server, you will be prompted to register it as a service.',
    ja: '保存時にローカルでこのスクリプトを実行します。HTTP サーバー型の場合は常駐登録を確認します。',
    ko: '저장 후 로컬에서 이 스크립트를 실행합니다. 자체 HTTP 서버를 띄우면 상주 서비스로 등록할지 묻습니다.',
  ),
  '显示名（可选）': (
    en: 'Display Name (optional)',
    ja: '表示名（任意）',
    ko: '표시 이름 (선택 사항)',
  ),
  '留空也行：拉取频道时会自动用列表标题或首个分组命名': (
    en: 'Optional: auto-filled from playlist title or first group',
    ja: '空欄でも可（取得時にタイトルまたは最初のグループから自動設定）',
    ko: '비워 두면 목록 제목이나 첫 번째 그룹 이름으로 자동 지정됩니다',
  ),
  '读取列表自动取名字': (
    en: 'Auto-detect name from playlist',
    ja: 'リストから名前を自動取得',
    ko: '목록에서 이름 자동 가져오기',
  ),
  '拉取列表时的请求头（可选）': (
    en: 'Request Headers (optional)',
    ja: 'リクエストヘッダー（任意）',
    ko: '요청 헤더 (선택 사항)',
  ),
  '只对这个源生效；全局请求头在「设置」页': (
    en: 'Applies to this source only; global headers are in Settings',
    ja: 'このソースにのみ適用（全体設定は「設定」へ）',
    ko: '이 소스에만 적용됩니다 (전역 헤더는 "설정" 탭)',
  ),
  '拉取中…': (
    en: 'Fetching…',
    ja: '取得中…',
    ko: '불러오는 중…',
  ),
  '保存并拉取': (
    en: 'Save & Fetch',
    ja: '保存して取得',
    ko: '저장 및 가져오기',
  ),
  '适应画面': (
    en: 'Fit',
    ja: '画面に合わせる',
    ko: '화면에 맞춤',
  ),
  '填满屏幕': (
    en: 'Fill',
    ja: '画面いっぱい',
    ko: '화면 채우기',
  ),
  '按宽铺满': (
    en: 'Fit Width',
    ja: '幅に合わせる',
    ko: '너비에 맞춤',
  ),
  '按高铺满': (
    en: 'Fit Height',
    ja: '高さに合わせる',
    ko: '높이에 맞춤',
  ),
  '星期一': (
    en: 'Monday',
    ja: '月曜日',
    ko: '월요일',
  ),
  '星期二': (
    en: 'Tuesday',
    ja: '火曜日',
    ko: '화요일',
  ),
  '星期三': (
    en: 'Wednesday',
    ja: '水曜日',
    ko: '수요일',
  ),
  '星期四': (
    en: 'Thursday',
    ja: '木曜日',
    ko: '목요일',
  ),
  '星期五': (
    en: 'Friday',
    ja: '金曜日',
    ko: '금요일',
  ),
  '星期六': (
    en: 'Saturday',
    ja: '土曜日',
    ko: '토요일',
  ),
  '星期日': (
    en: 'Sunday',
    ja: '日曜日',
    ko: '일요일',
  ),
  'IPTV 频道网 · IPv4 直播源': (
    en: 'IPTV Hacks · IPv4 Live',
    ja: 'IPTV Hacks · IPv4',
    ko: 'IPTV Hacks · IPv4',
  ),
  'iptv-org · 全站索引': (
    en: 'iptv-org · Full Index',
    ja: 'iptv-org · 全チャンネル',
    ko: 'iptv-org · 전체 인덱스',
  ),
  'iptv-org · 中文频道': (
    en: 'iptv-org · Chinese',
    ja: 'iptv-org · 中国語',
    ko: 'iptv-org · 중국어 채널',
  ),
  'iptv-org · 中国大陆': (
    en: 'iptv-org · Mainland China',
    ja: 'iptv-org · 中国本土',
    ko: 'iptv-org · 중국 본토',
  ),
};
