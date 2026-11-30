/// StreamTV 平台无关核心：M3U 方言解析、回看 URL 构造、XMLTV 节目单、取数层。
library streamtv_core;

export 'src/attribute_line.dart'
    show AttributeLine, parseAttributeLine, parseHeaderLine;
export 'src/catchup.dart' show CatchupBuilder, CatchupWindow, expand;
export 'src/channel_index.dart'
    show
        NameMatch,
        channelMergeKey,
        cleanChannelDisplayName,
        matchChannels,
        nameMatch,
        normalizeChannelName,
        qualityLabelOf;
export 'src/config_backup.dart'
    show
        BackupChannelGroup,
        BackupEpgSource,
        BackupGroup,
        BackupRoutePref,
        BackupScriptService,
        BackupSource,
        BackupUrlFix,
        ConfigBackup,
        ConfigBackupException,
        backupSettingKeys,
        credentialHeaderCount,
        credentialHeaderName;
export 'src/http_headers.dart'
    show mergeHeaderLayers, parseHeaderLines, formatHeaderLines;
export 'src/m3u_parser.dart' show M3UParser;
export 'src/m3u_writer.dart' show encodeM3U;
export 'src/local_media.dart'
    show
        LocalProbe,
        LocalVideoFile,
        VideoCategory,
        VideoScanResult,
        classifyVideo,
        isVideoFile,
        parseFfprobeJson,
        scanVideoFiles,
        videoFileExtensions;
export 'src/media_info.dart'
    show MediaInfo, parseBitrate, parseCodecName, formatBitrate;
export 'src/models.dart';
export 'src/playlist_loader.dart'
    show
        PlaylistLoader,
        PlaylistFetchResult,
        FetchException,
        decodeBytes,
        githubRawMirrors,
        isGzipBytes;
export 'src/playlist_links.dart' show extractPlaylistLinks;
export 'src/script_service.dart'
    show
        ScriptService,
        ServiceSnapshot,
        ServiceStatus,
        parsePortFromText,
        parseListeningPorts,
        readListeningPorts,
        detectRoutesFromSource,
        detectEndpoints,
        defaultEndpointProbe,
        looksLikePlaylist,
        defaultEndpointPaths,
        pickFreePort,
        readLanAddress;
export 'src/script_source.dart'
    show
        ScriptSource,
        ScriptException,
        ScriptKind,
        ProcessRunner,
        ScriptResult,
        findInterpreter,
        looksLikeHttpServer,
        httpServerHints;
export 'src/source_probe.dart'
    show SourceProbe, ProbeResult, ProbeOutcome, probeBatch;
export 'src/source_name.dart'
    show suggestSourceName, sourceLabel, unnamedSourceName;
export 'src/xmltv.dart'
    show
        EpgChannel,
        EpgIndex,
        Programme,
        XmltvParser,
        parseXmltvDate,
        parseXmltvDuration;
