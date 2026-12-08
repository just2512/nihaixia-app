import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

import '../data/ai_model_config_repository.dart';
import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_task_model_selection.dart';
import '../services/ai_credential_vault.dart';
import '../services/local_ai_embedding_asset_import_service.dart';
import '../utils/fold_aware_routes.dart';

typedef AiModelSettingsAsyncExecutor = Future<T?> Function<T>(
  Future<T> Function() operation,
);

enum _CloudConsentDialogAction { save, revoke }

/// App-wide Provider, Model and task configuration UI.
/// It never probes a provider, discovers models, sends test requests or routes automatically.
class AiModelSettingsScreen extends StatefulWidget {
  const AiModelSettingsScreen({
    super.key,
    AiRuntimeKind? runtimeScope,
    AiModelConfigRepository? repository,
    AiCredentialVault? credentialVault,
    AiCloudReasoningConsentRepository? consentRepository,
    AiModelSettingsAsyncExecutor? asyncExecutor,
    LocalAiEmbeddingAssetImportService? embeddingAssetImportService,
  })  : _runtimeScope = runtimeScope,
        _repository = repository,
        _credentialVault = credentialVault,
        _consentRepository = consentRepository,
        _asyncExecutor = asyncExecutor,
        _embeddingAssetImportService = embeddingAssetImportService;

  final AiRuntimeKind? _runtimeScope;
  final AiModelConfigRepository? _repository;
  final AiCredentialVault? _credentialVault;
  final AiCloudReasoningConsentRepository? _consentRepository;
  final AiModelSettingsAsyncExecutor? _asyncExecutor;
  final LocalAiEmbeddingAssetImportService? _embeddingAssetImportService;

  @override
  State<AiModelSettingsScreen> createState() => _AiModelSettingsScreenState();
}

class _AiModelSettingsScreenState extends State<AiModelSettingsScreen> {
  static const _unset = '__unset__';
  static const _inherit = '__inherit_text__';
  static const _deterministic = '__deterministic__';

  late final AiModelConfigRepository _repository =
      widget._repository ?? AiModelConfigRepository();
  late final AiCloudReasoningConsentRepository _consentRepository =
      widget._consentRepository ?? AiCloudReasoningConsentRepository();
  late final LocalAiEmbeddingAssetImportService _embeddingAssetImportService =
      widget._embeddingAssetImportService ??
      LocalAiEmbeddingAssetImportService(repository: _repository);

  AiCredentialVault? _vault;
  String? _vaultError;
  bool _loading = true;
  bool _importingLocalEmbedding = false;
  List<AiProviderConfig> _providers = const [];
  List<AiModelConfig> _models = const [];
  List<AiLocalModelAsset> _assets = const [];
  List<AiTaskModelSelection> _selections = const [];
  final Map<String, bool?> _credentialExists = {};
  final Map<String, AiCloudReasoningConsent?> _cloudConsents = {};
  final Map<String, bool> _cloudConsentReadSucceeded = {};
  final Set<String> _cloudConsentBusy = {};

  @override
  void initState() {
    super.initState();
    _vault = widget._credentialVault;
    if (_vault == null) {
      try {
        _vault = AiCredentialVault();
      } on AiCredentialVaultException catch (error) {
        _vaultError = error.code;
      } catch (_) {
        _vaultError = 'AI_CREDENTIAL_PLATFORM_UNAVAILABLE';
      }
    }
    _reload();
  }

  Future<T?> _execute<T>(Future<T> Function() operation) async {
    final executor = widget._asyncExecutor;
    if (executor != null) return executor(operation);
    return operation();
  }

  Future<void> _reload() async {
    if (mounted) setState(() => _loading = true);
    try {
      final values = await _execute(() => Future.wait<Object>([
        _repository.listProviders(),
        _repository.listModelConfigs(),
        _repository.listLocalAssets(),
        _repository.listTaskSelections(),
      ]));
      if (values == null) throw StateError('AI_MODEL_SETTINGS_READ_DID_NOT_COMPLETE');
      final providers = values[0] as List<AiProviderConfig>;
      final credentials = <String, bool?>{};
      for (final provider in providers) {
        final reference = provider.credentialRef;
        if (reference == null) {
          credentials[provider.providerId] = false;
        } else if (_vault == null) {
          credentials[provider.providerId] = null;
        } else {
          try {
            credentials[provider.providerId] = await _execute(() => _vault!.exists(reference));
          } catch (_) {
            credentials[provider.providerId] = null;
          }
        }
      }
      final cloudConsents = <String, AiCloudReasoningConsent?>{};
      final cloudConsentReadSucceeded = <String, bool>{};
      for (final provider in providers) {
        try {
          cloudConsents[provider.providerId] =
              await _execute<AiCloudReasoningConsent?>(
            () => _consentRepository.loadForProvider(provider),
          );
          cloudConsentReadSucceeded[provider.providerId] = true;
        } catch (_) {
          cloudConsents[provider.providerId] = null;
          cloudConsentReadSucceeded[provider.providerId] = false;
        }
      }
      if (!mounted) return;
      setState(() {
        _providers = providers;
        _models = values[1] as List<AiModelConfig>;
        _assets = values[2] as List<AiLocalModelAsset>;
        _selections = values[3] as List<AiTaskModelSelection>;
        _credentialExists
          ..clear()
          ..addAll(credentials);
        _cloudConsents
          ..clear()
          ..addAll(cloudConsents);
        _cloudConsentReadSucceeded
          ..clear()
          ..addAll(cloudConsentReadSucceeded);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('读取模型配置失败：' + _safeError(error));
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _safeError(Object error) {
    if (error is AiCredentialVaultException) return error.code;
    if (error is StateError) return error.message.toString();
    if (error is ArgumentError) {
      return error.message?.toString() ?? 'CONFIG_INVALID';
    }
    return 'CONFIG_OPERATION_FAILED';
  }

  static String? _required(String? value) =>
      value == null || value.trim().isEmpty ? '此项不能为空' : null;

  T? _first<T>(Iterable<T> values) => values.isEmpty ? null : values.first;

  AiTaskModelSelection? _selection(AiTaskKind task) =>
      _first(_selections.where((entry) => entry.taskKind == task));

  AiModelConfig? _modelById(String? modelConfigId) {
    if (modelConfigId == null) return null;
    return _first(_models.where((model) => model.modelConfigId == modelConfigId));
  }

  AiProviderConfig? _providerById(String? providerId) {
    if (providerId == null) return null;
    return _first(_providers.where((provider) => provider.providerId == providerId));
  }

  AiLocalModelAsset? _assetById(String? localAssetId) {
    if (localAssetId == null) return null;
    return _first(_assets.where((asset) => asset.localAssetId == localAssetId));
  }

  String? _modelUnavailableReason(AiModelConfig model) {
    if (!model.enabled) return '模型已停用';
    if (model.runtimeKind == AiRuntimeKind.cloud) {
      final providerId = model.providerId;
      if (providerId == null || providerId.trim().isEmpty) {
        return '供应商关联缺失';
      }
      final provider = _providerById(providerId);
      if (provider == null) return '供应商配置缺失';
      if (!provider.enabled) return '供应商已停用';
      return null;
    }

    final assetId = model.localAssetId;
    if (assetId == null || assetId.trim().isEmpty) {
      return '本地模型资产关联缺失';
    }
    final asset = _assetById(assetId);
    if (asset == null) return '本地模型资产缺失';
    if (asset.installStatus != 'installed') {
      return '本地模型资产状态：${asset.installStatus}';
    }
    return null;
  }

  String? get _textModelUnavailableReason {
    final selection = _selection(AiTaskKind.textReasoning);
    if (selection == null ||
        selection.selectionMode != AiTaskModelSelectionMode.explicit) {
      return '默认文本模型未显式配置';
    }
    final model = _modelById(selection.modelConfigId);
    if (model == null) return '默认文本模型配置缺失';
    if (model.taskKind != AiTaskKind.textReasoning) {
      return '默认文本模型任务类型不匹配';
    }
    return _modelUnavailableReason(model);
  }

  bool get _hasTextSelection => _textModelUnavailableReason == null;

  bool get _hasTextSelectionInScope {
    if (!_hasTextSelection) return false;
    if (widget._runtimeScope == null) return true;
    final textSelection = _selection(AiTaskKind.textReasoning);
    final textModel = _modelById(textSelection?.modelConfigId);
    return textModel?.runtimeKind == widget._runtimeScope;
  }

  String _taskLabel(AiTaskKind task) {
    switch (task) {
      case AiTaskKind.textReasoning:
        return '文本推理';
      case AiTaskKind.imageUnderstanding:
        return '图片理解';
      case AiTaskKind.audioUnderstanding:
        return '音频理解';
      case AiTaskKind.embedding:
        return 'Embedding';
      case AiTaskKind.reranking:
        return 'Reranker';
    }
  }

  bool get _showCloudSettings =>
      widget._runtimeScope == null ||
      widget._runtimeScope == AiRuntimeKind.cloud;

  bool get _showLocalSettings =>
      widget._runtimeScope == null ||
      widget._runtimeScope == AiRuntimeKind.local;

  String _runtimeLabel(AiRuntimeKind runtime) =>
      runtime == AiRuntimeKind.local ? '本地' : '云端';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cloudModels = _models
        .where((model) => model.runtimeKind == AiRuntimeKind.cloud)
        .toList();
    final localModels = _models
        .where((model) => model.runtimeKind == AiRuntimeKind.local)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget._runtimeScope == AiRuntimeKind.local
            ? '本地 AI 模型与任务'
            : widget._runtimeScope == AiRuntimeKind.cloud
                ? '云端 AI 供应商与模型'
                : 'AI 模型与供应商'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('配置边界', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 8),
                          const Text(
                            '此页面只保存本机配置，不会连接供应商、拉取模型清单或发送测试请求。'
                            '配置完整不代表服务已连通、模型能力已验证或适配器已实现。',
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '选择云端任务后，该任务所需的文本、图片、音频或候选片段会发送至所选供应商。',
                          ),
                          if (_vaultError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '当前平台的凭证保险库不可用（' + _vaultError! +
                                  '）；不要在此平台输入或保存 API Key。',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_showCloudSettings) ...[
                    _header(context, '云端供应商连接'),
                    if (_providers.isEmpty)
                      const ListTile(
                        title: Text('尚未配置供应商'),
                        subtitle: Text('按供应商提供的 HTTPS 地址和协议标识手工填写。'),
                      ),
                    ..._providers.map(_providerTile),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('add-provider'),
                        onPressed: _editProvider,
                        icon: const Icon(Icons.add),
                        label: const Text('添加供应商'),
                      ),
                    ),
                    const Divider(height: 32),
                    _header(context, '云端模型配置'),
                    if (cloudModels.isEmpty)
                      const ListTile(
                        title: Text('尚未配置云端模型'),
                        subtitle: Text('先添加供应商，再按任务类型手工录入模型 ID 和参数。'),
                      ),
                    ...cloudModels.map(_modelTile),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('add-model'),
                        onPressed:
                            _providers.any((provider) => provider.enabled)
                                ? _editModel
                                : null,
                        icon: const Icon(Icons.add),
                        label: const Text('添加云端模型配置'),
                      ),
                    ),
                  ],
                  if (_showLocalSettings) ...[
                    _header(context, '本地模型配置'),
                    if (localModels.isEmpty)
                      const ListTile(
                        title: Text('尚未登记本地模型'),
                        subtitle: Text('本地模型资产由 Native 导入器校验后登记；不会从云端供应商列表推断。'),
                      ),
                    ...localModels.map(_modelTile),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('EmbeddingGemma 文件导入',
                                style: theme.textTheme.titleMedium),
                            const SizedBox(height: 8),
                            const Text(
                              '当前仅支持固定版本 EmbeddingGemma 2 Text 270M。'
                              '文件会在设备端校验 SHA-256、LiteRT-LM 模型签名和输入长度后，登记到现有模型资产库。'
                              '此操作只导入和校验文件，不代表推理或 Find N2 App 路径已验收。'
                              'Local Reranker 导入仍未开放。',
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                key: const ValueKey('import-local-embedding-model'),
                                onPressed: defaultTargetPlatform == TargetPlatform.android &&
                                        !_importingLocalEmbedding
                                    ? _importLocalEmbeddingAsset
                                    : null,
                                icon: const Icon(Icons.file_open_outlined),
                                label: Text(_importingLocalEmbedding
                                    ? '正在导入…'
                                    : '导入 EmbeddingGemma 2 Text 270M'),
                              ),
                            ),
                            if (defaultTargetPlatform != TargetPlatform.android)
                              const Text('本地 Embedding 文件导入仅支持 Android。'),
                          ],
                        ),
                      ),
                    ),
                    if (_assets.isNotEmpty) ...[
                      _header(context, '已登记的本地资产'),
                      ..._assets.map(_assetTile),
                    ],
                  ],
                  const Divider(height: 32),
                  _header(context, '五类任务分配'),
                  const Text(
                    '任务映射在全应用范围内唯一生效；不会按助手或单次对话另建模型选择。',
                  ),
                  const SizedBox(height: 8),
                  ...AiTaskKind.values.map(_taskTile),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _header(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _providerTile(AiProviderConfig provider) {
    final exists = _credentialExists[provider.providerId];
    final keyStatus = provider.credentialRef == null
        ? 'API Key 未设置'
        : exists == true
            ? 'API Key 已保存在安全存储'
            : exists == false
                ? 'API Key 缺失'
                : '凭证状态未知';
    final enabledLabel = provider.enabled ? '已启用' : '已停用';
    final consent = _cloudConsents[provider.providerId];
    final consentKnown =
        _cloudConsentReadSucceeded[provider.providerId] == true;
    final consentStatus = !provider.enabled
        ? '\u4e91\u7aef\u6570\u636e\u8303\u56f4\uff1a\u4f9b\u5e94\u5546\u5df2\u505c\u7528\uff08\u6388\u6743\u4e0d\u751f\u6548\uff09'
        : !consentKnown
            ? '\u4e91\u7aef\u6570\u636e\u8303\u56f4\uff1a\u72b6\u6001\u672a\u77e5'
            : consent == null
                ? '\u4e91\u7aef\u6570\u636e\u8303\u56f4\uff1a\u672a\u6388\u6743'
                : '\u4e91\u7aef\u6570\u636e\u8303\u56f4\uff1a\u5df2\u6388\u6743 \u00b7 \u4f1a\u8bdd\u72b6\u6001' +
                    (consent.allowSessionState ? '\u5df2\u5141\u8bb8' : '\u672a\u5141\u8bb8') +
                    ' \u00b7 \u77e5\u8bc6\u5e93' +
                    (consent.allowKnowledge ? '\u5df2\u5141\u8bb8' : '\u672a\u5141\u8bb8') +
                    ' \u00b7 \u56fe\u7247' +
                    (consent.allowUserImage ? '\u5df2\u5141\u8bb8' : '\u672a\u5141\u8bb0') +
                    ' \u00b7 \u97f3\u9891' +
                    (consent.allowUserAudio ? '\u5df2\u5141\u8bb8' : '\u672a\u5141\u8bb8');
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(provider.displayName),
            subtitle: Text(
              '$enabledLabel · ${provider.protocolAdapterId}\n'
              '${provider.baseUrl}\n'
              '$keyStatus',
            ),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              tooltip: '供应商操作',
              onSelected: (value) {
                if (value == 'edit') _editProvider(provider);
                if (value == 'delete') _deleteProvider(provider);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('编辑')),
                PopupMenuItem(value: 'delete', child: Text('删除')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    consentStatus,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: ValueKey('provider-consent-${provider.providerId}'),
                  onPressed: !provider.enabled ||
                          _cloudConsentBusy.contains(provider.providerId)
                      ? null
                      : () => _manageCloudReasoningConsent(provider),
                  icon: const Icon(Icons.privacy_tip_outlined),
                  label: const Text('数据范围授权'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _manageCloudReasoningConsent(
    AiProviderConfig provider,
  ) async {
    if (!provider.enabled ||
        _cloudConsentBusy.contains(provider.providerId)) {
      return;
    }
    setState(() => _cloudConsentBusy.add(provider.providerId));
    var reloadAfterAction = false;
    try {
      final existing = await _execute<AiCloudReasoningConsent?>(
        () => _consentRepository.loadForProvider(provider),
      );
      if (!mounted) return;

      var allowSessionState = existing?.allowSessionState ?? false;
      var allowKnowledge = existing?.allowKnowledge ?? false;
      var allowUserImage = existing?.allowUserImage ?? false;
      var allowUserAudio = existing?.allowUserAudio ?? false;
      final action = await showFoldAwareDialog<_CloudConsentDialogAction>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('云端数据范围授权'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('授权对象：${provider.displayName}'),
                    const SizedBox(height: 4),
                    SelectableText(
                      '${provider.protocolAdapterId}\n${provider.baseUrl}',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '本授权绑定当前供应商 ID、协议和 HTTPS 地址。'
                      '修改供应商协议或地址后，原授权自动失效。',
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      key: const ValueKey('provider-consent-user-text'),
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      onChanged: null,
                      title: const Text('本轮用户输入文本（必需）'),
                      subtitle: const Text(
                        '当前云端文本推理必须发送本轮问题；需要停止发送时，请撤销本授权。',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    SwitchListTile(
                      key: const ValueKey('provider-consent-session-state'),
                      contentPadding: EdgeInsets.zero,
                      value: allowSessionState,
                      onChanged: (value) =>
                          setDialogState(() => allowSessionState = value),
                      title: const Text('会话状态快照'),
                      subtitle: const Text(
                        '允许发送本轮 App 生成的有界结构化会话状态；默认关闭。',
                      ),
                    ),
                    SwitchListTile(
                      key: const ValueKey('provider-consent-knowledge'),
                      contentPadding: EdgeInsets.zero,
                      value: allowKnowledge,
                      onChanged: (value) =>
                          setDialogState(() => allowKnowledge = value),
                      title: const Text('本轮检索知识片段'),
                      subtitle: const Text(
                        '允许发送本轮检索并排序后的知识片段；默认关闭。',
                      ),
                    ),
                    SwitchListTile(
                      key: const ValueKey('provider-consent-user-image'),
                      contentPadding: EdgeInsets.zero,
                      value: allowUserImage,
                      onChanged: (value) =>
                          setDialogState(() => allowUserImage = value),
                      title: const Text('\u672c\u8f6e\u56fe\u7247\u9644\u4ef6'),
                      subtitle: const Text(
                        '\u5141\u8bb8\u5c06\u7528\u6237\u672c\u8f6e\u660e\u786e\u9644\u52a0\u7684\u56fe\u7247\u53d1\u9001\u7ed9\u5f53\u524d\u4f9b\u5e94\u5546\uff1b\u9ed8\u8ba4\u5173\u95ed\u3002',
                      ),
                    ),
                    SwitchListTile(
                      key: const ValueKey('provider-consent-user-audio'),
                      contentPadding: EdgeInsets.zero,
                      value: allowUserAudio,
                      onChanged: (value) =>
                          setDialogState(() => allowUserAudio = value),
                      title: const Text('本轮音频附件'),
                      subtitle: const Text(
                        '允许将用户本轮明确附加的音频发送给当前供应商；默认关闭。',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'API Key \u548c credentialRef \u4e0d\u5c5e\u4e8e\u6570\u636e\u8303\u56f4\u6388\u6743\u5185\u5bb9\uff0c\u4e0d\u4f1a\u5199\u5165\u6388\u6743\u8bb0\u5f55\u3002'
                      '\u5de5\u5177\u8c03\u7528\u4e0d\u5728\u6b64\u6388\u6743\u8303\u56f4\u5185\u3002',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, null),
                child: const Text('取消'),
              ),
              if (existing != null)
                TextButton(
                  key: const ValueKey('revoke-cloud-consent'),
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _CloudConsentDialogAction.revoke,
                  ),
                  child: const Text('撤销授权'),
                ),
              FilledButton(
                key: const ValueKey('save-cloud-consent'),
                onPressed: () => Navigator.pop(
                  dialogContext,
                  _CloudConsentDialogAction.save,
                ),
                child: const Text('保存授权'),
              ),
            ],
          ),
        ),
      );
      if (action == null) return;
      if (action == _CloudConsentDialogAction.revoke) {
        await _execute(
          () => _consentRepository.revokeForProvider(provider.providerId),
        );
        _message('已撤销该供应商的云端数据范围授权。');
      } else {
        await _execute(
          () => _consentRepository.saveForProvider(
            provider,
            allowUserText: true,
            allowSessionState: allowSessionState,
            allowKnowledge: allowKnowledge,
            allowUserImage: allowUserImage,
            allowUserAudio: allowUserAudio,
          ),
        );
        _message('云端数据范围授权已保存；未进行网络请求。');
      }
      reloadAfterAction = true;
    } catch (error) {
      _message('保存云端数据授权失败：${_safeError(error)}');
    } finally {
      if (mounted) {
        setState(() => _cloudConsentBusy.remove(provider.providerId));
      }
      if (reloadAfterAction && mounted) await _reload();
    }
  }

  Widget _modelTile(AiModelConfig model) {
    final provider = model.providerId == null
        ? null
        : _first(_providers.where((p) => p.providerId == model.providerId));
    final asset = model.localAssetId == null
        ? null
        : _first(_assets.where((a) => a.localAssetId == model.localAssetId));
    String status;
    if (!model.enabled) {
      status = '模型已停用';
    } else if (model.runtimeKind == AiRuntimeKind.cloud) {
      if (provider == null) {
        status = '供应商配置缺失';
      } else if (!provider.enabled) {
        status = '供应商已停用';
      } else if (_credentialExists[provider.providerId] == false) {
        status = '凭证缺失';
      } else if (_credentialExists[provider.providerId] == null) {
        status = '凭证状态未知';
      } else {
        status = '配置已保存；未进行连通性探测';
      }
    } else {
      status = asset?.installStatus == 'installed'
          ? '资产登记为 installed；运行时仍需单独验证'
          : '本地资产状态：' + (asset?.installStatus ?? 'MISSING');
    }
    return Card(
      child: ListTile(
        leading: Icon(model.runtimeKind == AiRuntimeKind.cloud
            ? Icons.cloud_queue_outlined
            : Icons.memory_outlined),
        title: Text(model.displayName),
        subtitle: Text(
          _taskLabel(model.taskKind) + ' · ' + model.runtimeKind.key + '\n' +
              model.modelIdentifier + '\n' + status,
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          tooltip: '模型操作',
          onSelected: (value) {
            if (value == 'edit') {
              if (model.runtimeKind == AiRuntimeKind.cloud) {
                _editModel(model);
              } else {
                _message('本地资产模型在 Stage 5 runtime 完成前只读。');
              }
            }
            if (value == 'delete') _deleteModel(model);
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'edit',
              enabled: model.runtimeKind == AiRuntimeKind.cloud,
              child: const Text('编辑'),
            ),
            const PopupMenuItem(value: 'delete', child: Text('删除')),
          ],
        ),
      ),
    );
  }

  Future<int?> _requestEmbeddingInputLimit() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      return await showFoldAwareDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Embedding 输入长度'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '填写该模型文件内已编译支持的输入 Token 长度。'
                    'Native 导入器会读取模型元数据再次校验；不支持的值会拒绝安装。'
                    '这里不根据字符数估算，也不替模型猜测输入上限。',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey('local-embedding-max-input-tokens'),
                    controller: controller,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '最大输入 Token',
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value?.trim() ?? '');
                      return parsed == null ||
                              parsed <= 0 ||
                              parsed > 2147483647
                          ? '请输入有效的正整数'
                          : null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const ValueKey('confirm-local-embedding-import'),
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, int.parse(controller.text.trim()));
              },
              child: const Text('选择模型文件'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _importLocalEmbeddingAsset() async {
    if (_importingLocalEmbedding) return;
    final maxInputTokens = await _requestEmbeddingInputLimit();
    if (!mounted || maxInputTokens == null) return;

    setState(() => _importingLocalEmbedding = true);
    try {
      final asset = await _execute(
        () => _embeddingAssetImportService.importModel(
          maxInputTokens: maxInputTokens,
        ),
      );
      if (asset == null || !mounted) return;
      await _execute(() => _repository.saveModelConfig(AiModelConfig(
        modelConfigId: 'model_' + asset.localAssetId,
        displayName: 'EmbeddingGemma 2 Text 270M',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: asset.modelIdentifier,
        localAssetId: asset.localAssetId,
        enabled: true,
        modelRevision: asset.modelRevision,
        modelFingerprint: asset.sha256,
        tokenizerId: asset.tokenizerId,
        tokenizerRevision: asset.tokenizerRevision,
        maxInputTokens: asset.maxInputTokens,
        embeddingDimension: asset.embeddingDimension,
        embeddingNormalization: asset.embeddingNormalization,
        maxBatchItems: asset.maxBatchItems,
      )));
      await _reload();
      if (!mounted) return;
      _message(
        'EmbeddingGemma 文件已校验并登记为本地模型；'
        '请在 Embedding 任务槽显式选择。推理和 Find N2 App 路径仍待验收。',
      );
    } catch (error) {
      _message('导入本地 Embedding 模型失败：' + _safeError(error));
    } finally {
      if (mounted) setState(() => _importingLocalEmbedding = false);
    }
  }

  Widget _assetTile(AiLocalModelAsset asset) => Card(
        child: ListTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text(asset.modelIdentifier),
          subtitle: Text(
            _taskLabel(asset.taskKind) + ' · ' + asset.runtimeAdapterId + '\n' +
                asset.modelFormat + ' · ' +
                asset.byteLength.toString() + ' bytes · ' +
                asset.installStatus + '\nSHA-256: ' + asset.sha256,
          ),
          isThreeLine: true,
        ),
      );

  Widget _taskTile(AiTaskKind task) {
    final selection = _selection(task);
    final models = _models
        .where((model) =>
            model.taskKind == task &&
            (widget._runtimeScope == null ||
                model.runtimeKind == widget._runtimeScope))
        .toList();
    final currentModel = selection?.selectionMode ==
            AiTaskModelSelectionMode.explicit
        ? _modelById(selection?.modelConfigId)
        : null;
    final current = selection == null
        ? _unset
        : selection.selectionMode == AiTaskModelSelectionMode.explicit
            ? selection.modelConfigId!
            : selection.selectionMode ==
                    AiTaskModelSelectionMode.inheritTextReasoning
                ? _inherit
                : _deterministic;
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(
        value: _unset,
        child: Text(task == AiTaskKind.textReasoning ? '未配置' : '不指定模型'),
      ),
      if ((task == AiTaskKind.imageUnderstanding ||
              task == AiTaskKind.audioUnderstanding) &&
          _hasTextSelectionInScope)
        const DropdownMenuItem(
          value: _inherit,
          child: Text('继承默认文本推理模型'),
        ),
      if (task == AiTaskKind.embedding || task == AiTaskKind.reranking)
        const DropdownMenuItem(
          value: _deterministic,
          child: Text('保持确定性处理（不调用模型）'),
        ),
      ...models.map((model) {
        final unavailableReason = _modelUnavailableReason(model);
        final runtimeLabel =
            model.runtimeKind == AiRuntimeKind.local ? '本地' : '云端';
        return DropdownMenuItem(
          value: model.modelConfigId,
          enabled: unavailableReason == null,
          child: Text(
            '$runtimeLabel \u00b7 ${model.displayName}' +
                (unavailableReason == null ? '' : '（$unavailableReason）'),
          ),
        );
      }),
    ];
    if (!items.any((item) => item.value == current)) {
      final selectedModelOutsideScope = currentModel != null &&
          widget._runtimeScope != null &&
          currentModel.runtimeKind != widget._runtimeScope;
      final inheritedTextModel = _modelById(
        _selection(AiTaskKind.textReasoning)?.modelConfigId,
      );
      final inheritedModelOutsideScope = current == _inherit &&
          inheritedTextModel != null &&
          widget._runtimeScope != null &&
          inheritedTextModel.runtimeKind != widget._runtimeScope;
      final currentLabel = selectedModelOutsideScope
          ? '当前已选${_runtimeLabel(currentModel.runtimeKind)}模型：'
              '${currentModel.displayName}；切换到${_runtimeLabel(currentModel.runtimeKind)} AI 修改'
          : inheritedModelOutsideScope
              ? '当前继承${_runtimeLabel(inheritedTextModel.runtimeKind)}文本模型；'
                  '切换到${_runtimeLabel(inheritedTextModel.runtimeKind)} AI 修改'
              : current == _inherit
                  ? '当前继承配置不可用（${_textModelUnavailableReason ?? '默认文本模型不可用'}）'
                  : '当前配置引用无效（模型配置不存在）';
      items.add(DropdownMenuItem(
        value: current,
        enabled: false,
        child: Text(currentLabel),
      ));
    }
    final help = switch (task) {
      AiTaskKind.textReasoning => '默认文本推理模型；必须显式选择。',
      AiTaskKind.imageUnderstanding => '可独立选择图片模型，或继承默认文本推理模型。',
      AiTaskKind.audioUnderstanding => '可独立选择音频模型，或继承默认文本推理模型。',
      AiTaskKind.embedding => '仅独立选择 Embedding；未配置时保留确定性召回。',
      AiTaskKind.reranking => '仅独立选择 Reranker；未配置时保留确定性排序。',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_taskLabel(task),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(help),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('task-selection-' + task.key),
              value: current,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '任务模型'),
              items: items,
              onChanged: (value) {
                if (value != null) _saveTaskSelection(task, value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveTaskSelection(AiTaskKind task, String value) async {
    try {
      if (value == _unset) {
        final hasInherited = _selections.any((entry) =>
            (entry.taskKind == AiTaskKind.imageUnderstanding ||
                entry.taskKind == AiTaskKind.audioUnderstanding) &&
            entry.selectionMode ==
                AiTaskModelSelectionMode.inheritTextReasoning);
        if (task == AiTaskKind.textReasoning && hasInherited) {
          _message('图片或音频任务正在继承默认文本模型；先修改这些任务，再取消文本模型。');
          return;
        }
        await _execute(() => _repository.clearTaskSelection(task));
      } else if (value == _inherit) {
        await _execute(() => _repository.saveTaskSelection(AiTaskModelSelection(
          taskKind: task,
          selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
        )));
      } else if (value == _deterministic) {
        await _execute(() => _repository.saveTaskSelection(AiTaskModelSelection(
          taskKind: task,
          selectionMode: AiTaskModelSelectionMode.deterministicUnconfigured,
        )));
      } else {
        await _execute(() => _repository.saveTaskSelection(AiTaskModelSelection(
          taskKind: task,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfigId: value,
        )));
      }
      await _reload();
    } catch (error) {
      _message('保存任务分配失败：' + _safeError(error));
    }
  }

  Future<void> _editProvider([AiProviderConfig? existing]) async {
    final name = TextEditingController(text: existing?.displayName ?? '');
    final adapter =
        TextEditingController(text: existing?.protocolAdapterId ?? '');
    final baseUrl = TextEditingController(text: existing?.baseUrl ?? '');
    final secret = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var enabled = existing?.enabled ?? true;
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '添加供应商' : '编辑供应商'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      key: const ValueKey('provider-display-name'),
                      controller: name,
                      decoration: const InputDecoration(labelText: '显示名称'),
                      validator: _required,
                    ),
                    TextFormField(
                      key: const ValueKey('provider-protocol-adapter'),
                      controller: adapter,
                      decoration: const InputDecoration(
                        labelText: '协议适配器标识',
                        helperText: '必须与已实现的 Adapter ID 完全一致；不会自动探测或推断。',
                      ),
                      validator: _required,
                      autocorrect: false,
                    ),
                    TextFormField(
                      key: const ValueKey('provider-base-url'),
                      controller: baseUrl,
                      decoration: const InputDecoration(
                        labelText: 'HTTPS 基础地址',
                        helperText: '仅保存 HTTPS 地址；不发送连通性测试请求。',
                      ),
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      validator: (value) {
                        if (_required(value) != null) return '请输入 HTTPS 地址';
                        final uri = Uri.tryParse(value!.trim());
                        if (uri == null ||
                            uri.scheme.toLowerCase() != 'https' ||
                            uri.host.isEmpty ||
                            uri.userInfo.isNotEmpty ||
                            uri.hasQuery ||
                            uri.hasFragment) {
                          return '必须是无 user-info、query 和 fragment 的 HTTPS 地址';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      key: const ValueKey('provider-api-key'),
                      controller: secret,
                      decoration: InputDecoration(
                        labelText: existing?.credentialRef == null
                            ? 'API Key（可稍后设置）'
                            : '替换 API Key（留空保持原值）',
                        helperText: '密钥仅写入系统安全存储；不会回显。',
                      ),
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启用供应商'),
                      value: enabled,
                      onChanged: (value) =>
                          setDialogState(() => enabled = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, {
                  'displayName': name.text.trim(),
                  'protocolAdapterId': adapter.text.trim(),
                  'baseUrl': baseUrl.text.trim(),
                  'secret': secret.text,
                  'enabled': enabled,
                });
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (values == null) {
      _dispose([name, adapter, baseUrl, secret]);
      return;
    }

    String? newReference;
    try {
      final newSecret = values['secret'] as String;
      final vault = _vault;
      var reference = existing?.credentialRef;
      if (newSecret.isNotEmpty) {
        if (vault == null) {
          throw const AiCredentialVaultUnsupportedPlatformException();
        }
        if (reference == null) {
          newReference = await _execute(() => vault.createCredential(newSecret));
          reference = newReference;
        } else {
          await _execute(() => vault.replaceCredential(reference!, newSecret));
        }
      }
      final providerId = existing?.providerId ??
          'provider_' + DateTime.now().toUtc().microsecondsSinceEpoch.toString();
      await _execute(() => _repository.saveProvider(AiProviderConfig(
        providerId: providerId,
        displayName: values['displayName'] as String,
        protocolAdapterId: values['protocolAdapterId'] as String,
        baseUrl: values['baseUrl'] as String,
        credentialRef: reference,
        enabled: values['enabled'] as bool,
      )));
      _message('供应商配置已保存；尚未进行网络探测。');
      await _reload();
    } catch (error) {
      if (newReference != null) {
        try {
          if (_vault != null) await _execute(() => _vault!.deleteCredential(newReference!));
        } catch (_) {
          _message('配置保存失败，且新凭证清理状态未知；请检查安全存储。');
        }
      }
      _message('保存供应商失败：' + _safeError(error));
    } finally {
      _dispose([name, adapter, baseUrl, secret]);
    }
  }

  Future<void> _deleteProvider(AiProviderConfig provider) async {
    if (_models.any((model) => model.providerId == provider.providerId)) {
      _message('该供应商仍被模型配置引用；先删除或改绑相关模型。');
      return;
    }
    final confirm = await showFoldAwareDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除供应商？'),
        content: Text(
          '将删除“' + provider.displayName +
              '”的本地配置，并尝试清理其安全存储凭证。不会联系供应商。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final oldReference = provider.credentialRef;
    if (oldReference != null && _vault == null) {
      _message('凭证保险库不可用；为避免留下无法清理的密钥，已取消删除。');
      return;
    }
    try {
      // Keep the credential reference attached until the repository's
      // transaction confirms that no ModelConfig references this Provider.
      // If a concurrent writer creates a reference while the dialog is open,
      // deleteProvider rejects the delete and the original row/Vault stay intact.
      await _execute(() => _repository.deleteProvider(provider.providerId));
      var consentCleanupSucceeded = true;
      try {
        await _execute(
          () => _consentRepository.revokeForProvider(provider.providerId),
        );
      } catch (_) {
        // A missing Provider cannot pass loadForProvider identity validation,
        // but still report if its orphaned local consent row could not be removed.
        consentCleanupSucceeded = false;
      }
      if (oldReference != null) {
        try {
          await _execute(() => _vault!.deleteCredential(oldReference));
        } catch (_) {
          _message('供应商已删除，但安全存储中的旧凭证清理失败；需要后续清理。');
        }
      }
      await _reload();
      if (!consentCleanupSucceeded) {
        _message('供应商已删除，但本地授权记录清理状态未知。');
      }
    } catch (error) {
      _message('删除供应商失败：' + _safeError(error));
    }
  }

  Future<void> _editModel([AiModelConfig? existing]) async {
    if (existing?.runtimeKind == AiRuntimeKind.local) {
      _message('本地模型配置由 Stage 5 的资产导入与运行时流程提供。');
      return;
    }
    final name = TextEditingController(text: existing?.displayName ?? '');
    final identifier =
        TextEditingController(text: existing?.modelIdentifier ?? '');
    final protocol =
        TextEditingController(text: existing?.apiProtocolId ?? '');
    final modelRevision =
        TextEditingController(text: existing?.modelRevision ?? '');
    final tokenizerId =
        TextEditingController(text: existing?.tokenizerId ?? '');
    final tokenizerRevision =
        TextEditingController(text: existing?.tokenizerRevision ?? '');
    // Model-specific limits are not portable across providers or model IDs.
    // New configurations start UNKNOWN/blank; users must enter traceable
    // published limits instead of inheriting invented generic defaults.
    final contextWindow = TextEditingController(
        text: existing?.contextWindowTokens?.toString() ?? '');
    final maxOutput = TextEditingController(
        text: existing?.maxOutputTokens?.toString() ?? '');
    final maxInput = TextEditingController(
        text: existing?.maxInputTokens?.toString() ?? '');
    final dimension = TextEditingController(
        text: existing?.embeddingDimension?.toString() ?? '');
    final maxBatch = TextEditingController(
        text: existing?.maxBatchItems?.toString() ?? '');
    final maxCandidates = TextEditingController(
        text: existing?.maxCandidates?.toString() ?? '');
    final maxCandidateTokens = TextEditingController(
        text: existing?.maxCandidateTokens?.toString() ?? '');
    final outputProtocol =
        TextEditingController(text: existing?.outputProtocolId ?? '');
    final formKey = GlobalKey<FormState>();
    var task = existing?.taskKind ?? AiTaskKind.textReasoning;
    // A new model must be explicitly bound by the user. Do not silently pick
    // the first configured provider when multiple connections may exist.
    var providerId = existing?.providerId;
    final providerItems = _providers
        .where((provider) =>
            provider.enabled || provider.providerId == existing?.providerId)
        .map((provider) => DropdownMenuItem(
              value: provider.providerId,
              enabled: provider.enabled,
              child: Text(
                provider.displayName +
                    (provider.enabled ? '' : '（已停用）'),
              ),
            ))
        .toList(growable: true);
    if (existing?.providerId != null &&
        !_providers.any(
          (provider) => provider.providerId == existing!.providerId,
        )) {
      // Preserve a broken historical reference as a disabled current value
      // so Flutter Dropdown never receives a value without a matching item.
      providerItems.add(DropdownMenuItem(
        value: existing!.providerId,
        enabled: false,
        child: const Text('当前供应商配置缺失'),
      ));
    }
    var enabled = existing?.enabled ?? true;
    String? normalization = existing?.embeddingNormalization;

    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? '添加云端模型' : '编辑云端模型'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      key: const ValueKey('model-display-name'),
                      controller: name,
                      decoration: const InputDecoration(labelText: '显示名称'),
                      validator: _required,
                    ),
                    DropdownButtonFormField<AiTaskKind>(
                      key: const ValueKey('model-task-kind'),
                      value: task,
                      decoration: const InputDecoration(labelText: '任务类型'),
                      items: AiTaskKind.values
                          .map((kind) => DropdownMenuItem(
                                value: kind,
                                child: Text(_taskLabel(kind)),
                              ))
                          .toList(growable: false),
                      onChanged: existing == null
                          ? (value) {
                              if (value != null) {
                                setDialogState(() => task = value);
                              }
                            }
                          : null,
                    ),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('model-provider'),
                      value: providerId,
                      hint: const Text('请选择供应商'),
                      decoration: const InputDecoration(labelText: '供应商'),
                      items: providerItems,
                      onChanged: (value) =>
                          setDialogState(() => providerId = value),
                      validator: (value) {
                        if (value == null) return '请选择已启用的供应商';
                        final selected = _first(_providers.where(
                          (provider) => provider.providerId == value,
                        ));
                        if (selected == null) {
                          return '当前供应商配置缺失，请改绑至已启用的供应商';
                        }
                        return !selected.enabled
                            ? '当前供应商已停用，请改绑至已启用的供应商'
                            : null;
                      },
                    ),
                    TextFormField(
                      key: const ValueKey('model-identifier'),
                      controller: identifier,
                      decoration: const InputDecoration(
                        labelText: '供应商模型 ID',
                        helperText: '手工录入供应商提供的模型 ID；不会自动拉取清单。',
                      ),
                      validator: _required,
                      autocorrect: false,
                    ),
                    TextFormField(
                      key: const ValueKey('model-api-protocol'),
                      controller: protocol,
                      decoration: const InputDecoration(
                        labelText: '模型 API 协议标识',
                        helperText: '必须匹配后续 Adapter 的协议合同；此处只保存字符串。',
                      ),
                      validator: _required,
                      autocorrect: false,
                    ),
                    TextFormField(
                      controller: modelRevision,
                      decoration:
                          const InputDecoration(labelText: '模型版本（可选）'),
                    ),
                    TextFormField(
                      controller: tokenizerId,
                      decoration:
                          const InputDecoration(labelText: 'Tokenizer ID（可选）'),
                    ),
                    TextFormField(
                      controller: tokenizerRevision,
                      decoration:
                          const InputDecoration(labelText: 'Tokenizer 版本（可选）'),
                    ),
                    if (task.isGenerative) ...[
                      _number(
                        contextWindow,
                        '上下文 Token 上限（可选）',
                        'model-context-window',
                        optional: true,
                      ),
                      _number(maxOutput, '最大输出 Token', 'model-max-output'),
                    ] else if (task == AiTaskKind.embedding) ...[
                      _number(maxInput, '最大输入 Token', 'model-max-input'),
                      _number(dimension, '向量维度',
                          'model-embedding-dimension'),
                      DropdownButtonFormField<String>(
                        key: const ValueKey('model-embedding-normalization'),
                        value: normalization,
                        hint: const Text('请选择归一化策略'),
                        decoration:
                            const InputDecoration(labelText: '向量归一化'),
                        validator: (value) =>
                            value == null ? '请选择归一化策略' : null,
                        items: const [
                          DropdownMenuItem(
                              value: 'none', child: Text('不归一化')),
                          DropdownMenuItem(value: 'l2', child: Text('L2')),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => normalization = value);
                          }
                        },
                      ),
                      _number(maxBatch, '最大批量条数',
                          'model-max-batch-items'),
                    ] else ...[
                      _number(maxInput, '最大输入 Token', 'model-max-input'),
                      _number(maxCandidates, '最大候选条数',
                          'model-max-candidates'),
                      _number(maxCandidateTokens, '单候选 Token 上限',
                          'model-max-candidate-tokens'),
                      TextFormField(
                        key: const ValueKey('model-output-protocol'),
                        controller: outputProtocol,
                        decoration:
                            const InputDecoration(labelText: '重排输出协议标识'),
                        validator: _required,
                      ),
                    ],
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启用模型配置'),
                      value: enabled,
                      onChanged: (value) =>
                          setDialogState(() => enabled = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, {
                  'displayName': name.text.trim(),
                  'taskKind': task,
                  'providerId': providerId,
                  'modelIdentifier': identifier.text.trim(),
                  'apiProtocolId': protocol.text.trim(),
                  'modelRevision': modelRevision.text.trim(),
                  'tokenizerId': tokenizerId.text.trim(),
                  'tokenizerRevision': tokenizerRevision.text.trim(),
                  'contextWindowTokens': contextWindow.text.trim(),
                  'maxOutputTokens': maxOutput.text.trim(),
                  'maxInputTokens': maxInput.text.trim(),
                  'embeddingDimension': dimension.text.trim(),
                  'embeddingNormalization': normalization,
                  'maxBatchItems': maxBatch.text.trim(),
                  'maxCandidates': maxCandidates.text.trim(),
                  'maxCandidateTokens': maxCandidateTokens.text.trim(),
                  'outputProtocolId': outputProtocol.text.trim(),
                  'enabled': enabled,
                });
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );

    final controllers = [
      name,
      identifier,
      protocol,
      modelRevision,
      tokenizerId,
      tokenizerRevision,
      contextWindow,
      maxOutput,
      maxInput,
      dimension,
      maxBatch,
      maxCandidates,
      maxCandidateTokens,
      outputProtocol,
    ];
    if (values == null) {
      _dispose(controllers);
      return;
    }

    try {
      int number(String key) => int.parse(values[key] as String);
      int? optionalNumber(String key) {
        final value = (values[key] as String).trim();
        return value.isEmpty ? null : int.parse(value);
      }

      String? optional(String key) {
        final value = values[key] as String;
        return value.isEmpty ? null : value;
      }

      final selectedTask = values['taskKind'] as AiTaskKind;
      await _execute(() => _repository.saveModelConfig(AiModelConfig(
        modelConfigId: existing?.modelConfigId ??
            'model_' + DateTime.now().toUtc().microsecondsSinceEpoch.toString(),
        displayName: values['displayName'] as String,
        taskKind: selectedTask,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: values['modelIdentifier'] as String,
        providerId: values['providerId'] as String,
        apiProtocolId: values['apiProtocolId'] as String,
        enabled: values['enabled'] as bool,
        modelRevision: optional('modelRevision'),
        tokenizerId: optional('tokenizerId'),
        tokenizerRevision: optional('tokenizerRevision'),
        contextWindowTokens: selectedTask.isGenerative
            ? optionalNumber('contextWindowTokens')
            : null,
        maxOutputTokens:
            selectedTask.isGenerative ? number('maxOutputTokens') : null,
        maxInputTokens:
            selectedTask.isGenerative ? null : number('maxInputTokens'),
        embeddingDimension: selectedTask == AiTaskKind.embedding
            ? number('embeddingDimension')
            : null,
        embeddingNormalization: selectedTask == AiTaskKind.embedding
            ? values['embeddingNormalization'] as String
            : null,
        maxBatchItems: selectedTask == AiTaskKind.embedding
            ? number('maxBatchItems')
            : null,
        maxCandidates: selectedTask == AiTaskKind.reranking
            ? number('maxCandidates')
            : null,
        maxCandidateTokens: selectedTask == AiTaskKind.reranking
            ? number('maxCandidateTokens')
            : null,
        outputProtocolId: selectedTask == AiTaskKind.reranking
            ? values['outputProtocolId'] as String
            : null,
      )));
      _message('模型配置已保存；尚未验证供应商调用能力。');
      await _reload();
    } catch (error) {
      _message('保存模型失败：' + _safeError(error));
    } finally {
      _dispose(controllers);
    }
  }

  Widget _number(
    TextEditingController controller,
    String label,
    String key, {
    bool optional = false,
  }) =>
      TextFormField(
        key: ValueKey(key),
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          helperText: optional
              ? '可留空；未配置时仅在精确供应商 Token 预检成功后允许云端调用。'
              : '按该模型官方规格或可追溯资料填写；未知时不要猜测。',
        ),
        keyboardType: TextInputType.number,
        validator: (value) {
          final raw = value?.trim() ?? '';
          if (optional && raw.isEmpty) return null;
          final number = int.tryParse(raw);
          return number == null || number <= 0 ? '请输入正整数' : null;
        },
      );

  void _dispose(List<TextEditingController> controllers) {
    for (final controller in controllers) {
      controller.dispose();
    }
  }

  Future<void> _deleteModel(AiModelConfig model) async {
    final confirm = await showFoldAwareDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除模型配置？'),
        content: Text(
          '将删除“' + model.displayName +
              '”的本地模型配置。若仍被任务分配引用，系统会拒绝删除。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _execute(() => _repository.deleteModelConfig(model.modelConfigId));
      await _reload();
    } catch (error) {
      _message('删除模型失败：' + _safeError(error));
    }
  }
}
