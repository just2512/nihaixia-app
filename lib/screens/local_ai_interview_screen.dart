import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../utils/fold_aware_routes.dart';
import '../widgets/adaptive_master_detail.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../services/local_ai_service.dart';
import '../services/local_ai_transcript_restore_policy.dart';
import '../services/ai_trace.dart';
import '../services/ai_trace_runtime.dart';
import '../services/local_ai_attachment_store.dart';
import '../services/assistant_knowledge_context.dart';
import '../services/ai_cloud_embedding_app_retrieval.dart';
import '../services/ai_cloud_reranker_app_integration.dart';
import '../services/ai_runtime_access_coordinator.dart';
import '../services/ai_cloud_reasoning_app_runtime.dart';
import '../services/ai_cloud_reasoning_dispatcher.dart';
import '../services/ai_cloud_reasoning_invocation_service.dart';
import '../services/ai_cloud_image_app_runtime.dart';
import '../services/ai_cloud_image_invocation_service.dart' show AiCloudImageInvocationException;
import '../models/ai_cloud_image_request.dart';
import '../services/ai_openai_responses_image_adapter.dart' show AiCloudImageResponse;
import '../services/ai_openai_responses_image_adapter.dart' show AiOpenAiResponsesImageException;
import '../models/ai_evidence.dart';
import '../services/ai_context_resolver.dart';
import '../services/reasoning_knowledge_answer_adapter.dart';
import '../services/reasoning_request_prompt_formatter.dart';
import '../services/reasoning_action_proposal_adapter.dart';
import '../services/reasoning_action_proposal_gate.dart';
import '../services/assistant_tool_invocation_ledger.dart';
import '../services/assistant_reasoning_turn_ledger.dart';
import '../services/assistant_tool_execution_coordinator.dart';
import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import '../services/assistant_conversation_orchestrator.dart';
import '../services/headless_tool_dispatcher.dart';
import '../services/headless_tool_result_handler.dart';
import '../services/tool_result_reasoning_projection.dart';
import '../services/headless_tool_plan_result_handler.dart';
import '../services/assistant_tool_execution_plan_builder.dart';
import '../services/tool_argument_support.dart';
import '../services/tcm_interview_conversation_controller.dart';
import 'assistant_tool_router.dart';
import '../data/database_helper.dart';
import '../data/ai_model_config_repository.dart';
import '../data/saved_chart_repository.dart';
import '../data/assistant_conversation_store.dart';
import '../data/settings_repository.dart';
import '../models/tcm_interview_task_state.dart';
import '../models/session_state_snapshot.dart';
import '../services/session_state_snapshot_builder.dart';
import '../services/session_state_snapshot_prompt_formatter.dart';
import '../models/diagnosis.dart';
import '../models/bookmark.dart';
import '../models/diagnosis_result_codec.dart';
import '../models/zangfu_evidence.dart';
import '../models/assistant_tool_result.dart';
import '../models/tool_execution_plan.dart';
import '../services/context_resolution_gateway.dart';
import '../models/assistant_message_metadata.dart';
import '../models/ai_context_ref.dart';
import '../services/dosage_conversion_service.dart';
import 'assistant_history_screen.dart';
import '../theme/app_tokens.dart';
import '../data/formula_repository.dart';
import '../data/herb_repository.dart';
import '../data/acupuncture_repository.dart';
import '../data/acupoint_repository.dart';
import '../data/medical_case_data.dart';
import '../data/guji_data.dart';
import '../services/classic_search_service.dart';
import 'formula_detail_screen.dart';
import 'herb_detail_screen.dart';
import 'acupoint_detail_screen.dart';
import 'acupuncture_screen.dart';
import 'medical_case_detail_screen.dart';
import 'neijing_entries_screen.dart';
import 'markdown_doc_screen.dart';
import 'guji_library_screen.dart'; // GujiChapterScreen renders the exact resolved chapter.

/// Provenance for results returned by the existing deterministic DiagnosticEngine.
/// This is an engine origin, not a knowledge-base citation.
const _diagnosticEngineSourceIds = <String>[
  'local-engine:diagnostic-engine',
];

String _newReasoningRequestId(String? traceId) {
  if (traceId != null && RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(traceId)) {
    return traceId.toLowerCase();
  }
  final random = math.Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

bool _needsTcmKnowledgeForTool(AssistantMode mode, String toolId) =>
    mode == AssistantMode.tools &&
    const {'yunqi', 'dosage', 'ziwu_liuzhu'}.contains(toolId);

String _tcmToolKnowledgeQuery(String userText, AssistantToolDefinition tool) =>
    '${userText.trim()} ${tool.title}';

abstract interface class LocalAiImagePicker {
  Future<String?> pickCameraImagePath();
  Future<String?> pickGalleryImagePath();
  Future<String?> retrieveLostImagePath();
}

class _PluginLocalAiImagePicker implements LocalAiImagePicker {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<String?> pickCameraImagePath() async {
    final photo = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 1600,
      maxHeight: 1600,
      requestFullMetadata: false,
    );
    return photo?.path;
  }

  @override
  Future<String?> pickGalleryImagePath() async {
    final photo = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1600,
      maxHeight: 1600,
      requestFullMetadata: false,
    );
    return photo?.path;
  }

  @override
  Future<String?> retrieveLostImagePath() async {
    final response = await _picker.retrieveLostData();
    if (response.isEmpty || response.files == null ||
        response.files!.isEmpty) {
      return null;
    }
    return response.files!.first.path;
  }
}

typedef AiCloudTextReasoningScreenTestDispatcher = Future<ReasoningResponseDecodeResult> Function({
  required ReasoningRequest request,
  required AssistantKnowledgeContextResult knowledge,
  required String roleContext,
  required SessionStateSnapshot? sessionState,
});

class LocalAiInterviewScreen extends StatefulWidget {
  /// Suite-wide default for tests that intentionally exercise the Local path.
  /// Individual widget overrides and delayed resolver tests take precedence.
  @visibleForTesting
  static bool? testDefaultCloudTextSelection;

  /// Suite-wide default for tests that exercise no explicit Cloud media task.
  /// Per-widget resolver overrides take precedence when testing media routes.
  @visibleForTesting
  static bool? testDefaultCloudMediaTaskSelection;

  /// Ordinary Assistant widget suites do not exercise persisted Embedding
  /// task selection. Explicit retrieval tests inject [testCloudEmbeddingRetrieval].
  @visibleForTesting
  static bool? testDefaultEmbeddingTaskUnconfigured;

  const LocalAiInterviewScreen({
    super.key,
    this.service,
    this.isActive = true,
    this.imagePicker,
    this.attachmentStore,
    this.conversationStore,
    this.bookmarkWriter,
    this.shareDiagnosisText,
    this.copyPrescriptionText,
    this.preferredAnchorPoint,
    this.initialPrompt,
    this.contextRef = const {},
    this.contextualTitle,
    this.initialMode,
    this.sheetScrollController,
    this.contextualExplanationOnly = false,
    this.testToolRouteBuilder,
    this.testHeadlessToolExecutor,
    this.testSavedChartsLoader,
    this.traceRecorder,
    this.testCloudEmbeddingRetrieval,
    this.testCloudRerankerAppIntegration,
    this.testCloudTextSelection,
    this.testResolveCloudTextSelection,
    this.testCloudTextReasoningDispatcher,
    this.testCloudMediaTaskSelection,
    this.testCloudImageAttachmentDispatcher,
    this.initialUserMessage,
    this.autoSendInitialMessage = false,
    this.resolveContextualKnowledgeEntry = false,
    this.contextualToolResult,
  }) : assert(
          !autoSendInitialMessage ||
              (initialUserMessage != null && initialUserMessage != ''),
        ),
       assert(!resolveContextualKnowledgeEntry || contextualExplanationOnly);

  /// Injectable to verify initialization and error states without a native model.
  final LocalAiService? service;

  /// Whether the root navigation currently exposes this retained screen.
  /// Returning to the AI tab rechecks Native readiness without reloading E4B.
  final bool isActive;

  /// Optional camera/recovery adapter for deterministic attachment lifecycle tests.
  final LocalAiImagePicker? imagePicker;
  /// Injectable owner for local AI attachment files.
  final LocalAiAttachmentStore? attachmentStore;
  final AssistantConversationStore? conversationStore;

  /// Test seam for verifying the assistant's diagnosis bookmark action.
  @visibleForTesting
  final Future<int> Function(Bookmark bookmark)? bookmarkWriter;

  /// Test seam for verifying the unified assistant's diagnosis share action.
  @visibleForTesting
  final void Function(String text)? shareDiagnosisText;

  /// Test seam for verifying the exact prescription text sent to the clipboard.
  @visibleForTesting
  final Future<void> Function(String text)? copyPrescriptionText;

  /// Deterministic route seam for persistence/retry widget tests. Production
  /// callers leave this null and use the registered in-app tool page.
  @visibleForTesting
  final Widget Function(AssistantToolDefinition tool, AssistantToolArguments arguments)?
      testToolRouteBuilder;

  /// Test seam for forcing typed Headless results through the production validator.
  @visibleForTesting
  final FutureOr<AssistantToolResult> Function(Map<String, String> arguments)?
      testHeadlessToolExecutor;

  /// Test seam for saved-chart rows; production reads the user's local SQLite database.
  @visibleForTesting
  final Future<List<SavedChart>> Function()? testSavedChartsLoader;

  /// Legacy editable draft. New contextual interpretation entry points use
  /// [initialUserMessage] and keep source data out of the composer.
  final String? initialPrompt;

  /// Short, user-visible question submitted once after the local model is ready.
  final String? initialUserMessage;
  final bool autoSendInitialMessage;

  /// Re-resolves this exact App knowledge anchor and sends the full entry only
  /// through the internal model context on every contextual learning turn.
  final bool resolveContextualKnowledgeEntry;

  /// Stable context anchor persisted in message metadata for this conversation.
  final Map<String, String> contextRef;
  final String? contextualTitle;
  final AssistantMode? initialMode;
  /// Optional scroll controller supplied by DraggableScrollableSheet.
  final ScrollController? sheetScrollController;
  /// Prevents an anchored result/excerpt from being treated as a new tool request.
  final bool contextualExplanationOnly;

  /// Validated App tool result anchored to this contextual sheet (for example
  /// the dosage unit-conversion result). It is projected into request-local
  /// executionResults with an identity-only evidence pointer and is never
  /// serialized into the user-visible prompt text.
  final AssistantToolResult? contextualToolResult;

  /// Injectable recorder for deterministic per-turn TRACE tests.
  @visibleForTesting
  final AiTraceRecorder? traceRecorder;

  /// Isolates the Embedding retrieval callsite in privacy and routing tests.
  @visibleForTesting
  final AiCloudEmbeddingAppRetrieval? testCloudEmbeddingRetrieval;

  /// Ordinary Assistant widget tests keep absent Reranker selection off
  /// the persisted SQLite path unless a focused test explicitly opts in.
  @visibleForTesting
  static bool? testDefaultRerankerTaskUnconfigured;

  /// Isolates the Cloud Reranker callsite in ordering and failure-boundary tests.
  @visibleForTesting
  final AiCloudRerankerAppIntegration? testCloudRerankerAppIntegration;

  @visibleForTesting
  final bool? testCloudTextSelection;

  /// Controls the async persisted-selection lookup in startup widget tests.
  @visibleForTesting
  final Future<bool> Function()? testResolveCloudTextSelection;

  @visibleForTesting
  final AiCloudTextReasoningScreenTestDispatcher? testCloudTextReasoningDispatcher;

  @visibleForTesting
  final AiCloudMediaTaskSelectionTestResolver? testCloudMediaTaskSelection;

  @visibleForTesting
  final AiCloudImageAttachmentTestDispatcher? testCloudImageAttachmentDispatcher;

  /// Physical-panel anchor inherited from the control that opened this route.
  final Offset? preferredAnchorPoint;

  @override
  State<LocalAiInterviewScreen> createState() => _LocalAiInterviewScreenState();
}

typedef AiCloudMediaTaskSelectionTestResolver =
    Future<bool> Function(AiTaskKind taskKind);

typedef AiCloudImageAttachmentTestDispatcher =
    Future<AiCloudImageResponse> Function(AiCloudImageRequest request);

const _assistantWelcomeMessage =
    '你可以直接描述身体情况、询问中医知识，或提出工具任务。助手会先识别任务类型；意图不清时会先向你确认。';

class _AssistantTurnResponse {
  const _AssistantTurnResponse({
    required this.text,
    this.sourceIds = const [],
    this.knowledgeStatus,
    this.nativeInferenceStatus = AiTraceStatus.succeeded,
    this.protocolValidated = true,
    this.protocolFailureCode,
    this.reasoningRequestId,
    this.toolId,
    this.toolStatus,
    this.toolArguments = const {},
    this.historyBudgetState,
    this.historyKeptTurns,
    this.modelOutputEvidenceTrace,
    this.adapterResultEvidenceTrace,
  });

  final String text;
  final List<String> sourceIds;
  final String? knowledgeStatus;
  final AiTraceStatus nativeInferenceStatus;
  final bool protocolValidated;
  final String? protocolFailureCode;
  final String? reasoningRequestId;
  final String? toolId;
  final String? toolStatus;
  final Map<String, String> toolArguments;
  final LocalAiHistoryBudgetState? historyBudgetState;
  final int? historyKeptTurns;


  /// Observability-only payloads attached to the outer MODEL_OUTPUT and
  /// RESULT_VALIDATION trace events. Null when TRACE is disabled or the flow
  /// did not go through structured reasoning decode.
  final AiEvidenceTrace? modelOutputEvidenceTrace;
  final AiEvidenceTrace? adapterResultEvidenceTrace;

  String? get contextBoundaryNotice => localAiHistoryBudgetNotice(
        state: historyBudgetState,
        keptTurns: historyKeptTurns,
      );

  /// Only a bounded context notice is persisted; FULL_HISTORY_KEPT stays out of
  /// every normal turn's metadata.
  String? get persistedHistoryBudgetState =>
      historyBudgetState?.requiresBoundaryNotice == true
          ? historyBudgetState!.wireName
          : null;

  int? get persistedHistoryKeptTurns =>
      historyBudgetState?.requiresBoundaryNotice == true
          ? historyKeptTurns
          : null;

  _AssistantTurnResponse withHistoryBudget(
    LocalAiHistoryBudgetState? state,
    int? keptTurns,
  ) {
    if (state == null) return this;
    return _AssistantTurnResponse(
      text: text,
      sourceIds: sourceIds,
      knowledgeStatus: knowledgeStatus,
      nativeInferenceStatus: nativeInferenceStatus,
      protocolValidated: protocolValidated,
      protocolFailureCode: protocolFailureCode,
      reasoningRequestId: reasoningRequestId,
      toolId: toolId,
      toolStatus: toolStatus,
      toolArguments: toolArguments,
      historyBudgetState: state,
      historyKeptTurns: keptTurns,
      modelOutputEvidenceTrace: modelOutputEvidenceTrace,
      adapterResultEvidenceTrace: adapterResultEvidenceTrace,
    );
  }
}

/// Bounded user-authored context retained for symptom extraction and history replay.
/// It is not used for clinical screening or a model-call gate.
class _UserContextSnapshot {
  const _UserContextSnapshot({
    required this.text,
    required this.sourceTruncated,
  });

  final String text;
  final bool sourceTruncated;
}

class _LocalAiInterviewScreenState extends State<LocalAiInterviewScreen> {
  AiTraceRecorder get _traceRecorder => widget.traceRecorder ?? AiTraceRuntime.recorder;
  late final LocalAiService _service;
  late final LocalAiImagePicker _imagePicker;
  late final LocalAiAttachmentStore _attachmentStore;
  String? _imagePath;
  // Lost-camera-result recovery runs during initialization. Keep all
  // attachment-sensitive actions locked until it has completed.
  bool _attachmentBusy = true;
  final TextEditingController _inputController = TextEditingController();
  late final ScrollController _scrollController =
      widget.sheetScrollController ?? ScrollController();
  bool get _ownsScrollController => widget.sheetScrollController == null;
  final List<_InterviewMessage> _messages = [
    const _InterviewMessage(
      text: _assistantWelcomeMessage,
      isUser: false,
    ),
  ];

  LocalAiModelStatus? _status;
  bool _statusUnknown = false;
  // Task selection is resolved before choosing a runtime. Keep this phase
  // visually stable: an indeterminate progress bar prevents widget trees
  // from settling while the asynchronous SQLite lookup is still pending.
  bool _resolvingTaskSelection = true;
  bool _checking = false;
  bool _sending = false;
  // Prevent two rapid taps from pushing duplicate tool routes concurrently.
  bool _toolRouteActive = false;
  bool _extracting = false;
  bool _modelControlBusy = false;
  bool _structuredDiagnosisBusy = false;
  TcmInterviewConversationController? _tcmInterviewController;
  late Future<int?> _conversationIdFuture;
  AiRuntimeAccessCoordinator? _aiRuntimeAccessCoordinator;
  AiCloudReasoningAppRuntime? _cloudReasoningAppRuntime;
  bool _cloudTextSelected = false;
  bool _cloudImageTaskSelected = false;
  int _cloudMediaSelectionRevision = 0;
  AiCloudEmbeddingAppRetrieval? _cloudEmbeddingAppRetrieval;
  bool _embeddingAppInitializationPending = false;
  Future<void>? _embeddingAppInitialization;
  Future<void> _taskStateWrite = Future<void>.value();
  final Set<String> _persistedDiagnosisTaskIds = <String>{};
  LocalAiTranscriptRestoreResult? _pendingHistoryRestore;
  List<String> _pendingHistoryUserMessages = const [];
  bool _pendingHistoryUserMessagesTruncated = false;
  int _historyRestoreGeneration = 0;
  bool _contextualInitializationPending = false;
  bool _restoringPendingHistory = false;
  bool _contextRefInvalid = false;
  AssistantMode _assistantMode = AssistantMode.automatic;
  Map<String, String> _activeContextRef = const {};
  AssistantMode? _lastEffectiveMode;
  bool _pendingToolSelection = false;
  InvocationOrigin? _pendingToolOrigin;
  AssistantToolArguments? _pendingBaziArguments;
  AssistantToolArguments? _pendingZiweiArguments;
  AssistantToolArguments? _pendingGuanshaArguments;
  AssistantToolArguments? _pendingMeihuaArguments;
  AssistantToolArguments? _pendingChengguArguments;
  AssistantToolArguments? _pendingHuangdiSijiArguments;
  AssistantToolArguments? _pendingXiaoliurenArguments;
  AssistantToolArguments? _pendingYiJingArguments;
  AssistantToolArguments? _pendingDosageArguments;
  AssistantToolArguments? _pendingZiWuArguments;
  AssistantToolArguments? _pendingDreamArguments;
  AssistantToolArguments? _pendingShoushengDebtArguments;
  AssistantToolArguments? _pendingSavedChartsArguments;
  LocalAiSymptomDraft? _confirmedDraft;
  Map<String, String> _confirmedTenAnswers = const {};
  String? _error;
  String? _contextResolutionError;
  String? _pendingInitialUserMessage;
  bool _initialAutoSendStarted = false;
  bool _initialAutoSendInProgress = false;

  AssistantConversationStore get _conversationStore =>
      widget.conversationStore ?? DatabaseHelper.instance;

  bool get _cloudImageRuntimeReady =>
      _cloudImageTaskSelected &&
      (_aiRuntimeAccessCoordinator?.canUseCloudAi == true ||
          widget.testCloudImageAttachmentDispatcher != null);

  bool get _textRuntimeReady => _cloudTextSelected
      ? widget.testCloudTextSelection == true ||
          _aiRuntimeAccessCoordinator?.canUseCloudAi == true
      : _status?.ready == true;

  bool get _localRuntimeReady =>
      !_cloudTextSelected && _status?.ready == true;

  void _handleAiRuntimeAccessChanged() {
    if (mounted) setState(() {});
  }

  Future<bool> _hasExplicitCloudTextSelection() async {
    final override = widget.testCloudTextSelection;
    if (override != null) return override;
    final testResolver = widget.testResolveCloudTextSelection;
    if (testResolver != null) return testResolver();
    final testDefault = LocalAiInterviewScreen.testDefaultCloudTextSelection;
    if (testDefault != null) return testDefault;

    // Read configuration metadata only. The credential vault is opened only
    // after the shared access coordinator acknowledges ai_access and AI on.
    final repository = AiModelConfigRepository();
    final selection = await repository.getTaskSelection(AiTaskKind.textReasoning);
    if (selection == null) return false;
    if (selection.selectionMode != AiTaskModelSelectionMode.explicit ||
        selection.modelConfigId == null) {
      throw StateError('AI_TEXT_REASONING_SELECTION_INVALID');
    }
    final model = await repository.getModelConfig(selection.modelConfigId!);
    if (model == null || model.taskKind != AiTaskKind.textReasoning) {
      throw StateError('AI_TEXT_REASONING_MODEL_SELECTION_UNRESOLVED');
    }
    return model.runtimeKind == AiRuntimeKind.cloud;
  }

  String? _cloudReasoningFailureCode(Object error) {
    if (error is AiCloudReasoningAppRuntimeException) return error.code;
    if (error is AiCloudReasoningInvocationException) return error.code;
    if (error is AiCloudReasoningDispatchException) return error.code;
    if (error is AiCloudImageAppRuntimeException) return error.code;
    if (error is AiCloudImageInvocationException) return error.code;
    if (error is AiOpenAiResponsesImageException) return error.code;
    return null;
  }

  bool _cloudReasoningFailureIsAmbiguous(Object error) {
    // Selection, authorization, vault, consent, token-budget and schema
    // rejections happen before dispatch or are explicit provider responses.
    if (error is AiCloudReasoningAppRuntimeException ||
        error is AiCloudReasoningInvocationException ||
        error is AiCloudImageAppRuntimeException ||
        error is AiCloudImageInvocationException ||
        error is StateError ||
        error is ArgumentError) {
      return false;
    }
    if (error is AiCloudReasoningDispatchException) {
      return const {
        'AI_HTTP_TIMEOUT',
        'AI_HTTP_NETWORK_FAILED',
        'AI_HTTP_REQUEST_FAILED',
        'AI_OPENAI_CHAT_STREAM_READ_FAILED',
        'AI_OPENAI_CHAT_STREAM_INCOMPLETE',
      }.contains(error.code);
    }
    if (error is AiOpenAiResponsesImageException) {
      return const {
        'AI_HTTP_TIMEOUT',
        'AI_HTTP_NETWORK_FAILED',
        'AI_HTTP_REQUEST_FAILED',
      }.contains(error.code);
    }
    // An unclassified failure at the transport boundary is conservatively
    // UNKNOWN. It must not be replayed or rerouted to another runtime.
    return true;
  }

  // One conversation trace can pass through _send -> routing -> tool execution.
  // Keep the originating trace context explicit across those boundaries so
  // events from one request do not leak into another conversation.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextCoordinator =
        AiRuntimeAccessCoordinatorScope.maybeOf(context);
    if (!identical(nextCoordinator, _aiRuntimeAccessCoordinator)) {
      _aiRuntimeAccessCoordinator?.removeListener(_handleAiRuntimeAccessChanged);
      _aiRuntimeAccessCoordinator = nextCoordinator;
      _aiRuntimeAccessCoordinator?.addListener(_handleAiRuntimeAccessChanged);
    }
  }

  @override
  void initState() {
    super.initState();
    _contextRefInvalid = widget.contextRef.isNotEmpty &&
        AiContextRef.fromMetadata(widget.contextRef) == null;
    _activeContextRef = AiContextRef.normalizeMetadata(widget.contextRef);
    if (widget.initialMode != null) _assistantMode = widget.initialMode!;
    _service = widget.service ?? LocalAiService();
    _imagePicker = widget.imagePicker ?? _PluginLocalAiImagePicker();
    _attachmentStore = widget.attachmentStore ?? LocalAiAttachmentStore();
    final initialPrompt = widget.initialPrompt?.trim();
    if (initialPrompt != null && initialPrompt.isNotEmpty) {
      _inputController.text = initialPrompt;
      _inputController.selection = TextSelection.collapsed(
        offset: initialPrompt.length,
      );
    }
    _pendingInitialUserMessage = widget.autoSendInitialMessage
        ? widget.initialUserMessage?.trim()
        : null;
    _contextualInitializationPending =
        _activeContextRef.isNotEmpty || _contextRefInvalid;
    _conversationIdFuture = _contextualInitializationPending
        ? _initializeContextualConversation()
        : _createNewConversation();
    _refreshStatus();
    _recoverLostImage();
  }

  @override
  void didUpdateWidget(covariant LocalAiInterviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && !_checking && !_sending) {
      unawaited(_refreshStatus());
    }
  }

  Future<void> _refreshStatus({bool showProgress = false}) async {
    unawaited(_refreshCloudMediaTaskSelections());
    if (showProgress && mounted) {
      setState(() {
        _checking = true;
        _error = null;
      });
    }
    try {
      final cloudTextSelected = await _hasExplicitCloudTextSelection();
      if (!mounted) return;
      if (cloudTextSelected) {
        // Keep Local Text readiness independent from Cloud media readiness.
        await _aiRuntimeAccessCoordinator?.synchronize();
        if (!mounted) return;
        if (cloudTextSelected) {
          setState(() {
            _cloudTextSelected = true;
            _resolvingTaskSelection = false;
            _status = null;
            _statusUnknown = false;
            _checking = false;
            _error = _textRuntimeReady
                ? null
                : '云端 AI 当前不可用：请检查专业版 ai_access 授权与“使用 AI”总开关。';
          });
          if (_textRuntimeReady) unawaited(_tryAutoSendInitialMessage());
          return;
        }
      }
      setState(() {
        _resolvingTaskSelection = false;
        _checking = true;
        _cloudTextSelected = false;
      });
      final status = await _service.getStatus();
      final shouldClearStaleConversation = _statusUnknown && !status.ready;
      if (shouldClearStaleConversation) {
        await _deleteCachedAttachments([_imagePath]);
      }
      if (!mounted) return;
      if (shouldClearStaleConversation) {
        _conversationIdFuture = _createNewConversation();
        _lastEffectiveMode = null;
        _pendingToolSelection = false;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        _pendingYiJingArguments = null;
        _pendingDosageArguments = null;
        _pendingZiWuArguments = null;
        _pendingDreamArguments = null;
        _pendingShoushengDebtArguments = null;
        _pendingSavedChartsArguments = null;
        _pendingHistoryRestore = null;
        _pendingHistoryUserMessages = const [];
        _pendingHistoryUserMessagesTruncated = false;
      }
      setState(() {
        _status = status;
        _resolvingTaskSelection = false;
        _cloudTextSelected = false;
        _statusUnknown = false;
        _checking = false;
        if (shouldClearStaleConversation) {
          _messages
            ..clear()
            ..add(const _InterviewMessage(
              text: '已确认原生模型当前未就绪。此前会话已结束，重新加载模型后可开始新对话。',
              isUser: false,
            ));
          _confirmedDraft = null;
          _imagePath = null;
                  }
        _error = null;
      });
      if (status.ready && _pendingHistoryRestore != null) {
        await _restorePendingHistory();
      }
      if (status.ready) {
        unawaited(_tryAutoSendInitialMessage());
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _status = null;
        _resolvingTaskSelection = false;
        _statusUnknown = true;
        _checking = false;
        _error = error.message ?? '无法确认本地模型状态，请重新检查后继续。';
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _status = null;
        _resolvingTaskSelection = false;
        _statusUnknown = true;
        _checking = false;
        _error = '本地 E4B 推理目前仅接入 Android 版本，无法确认模型状态。';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = null;
        _resolvingTaskSelection = false;
        _statusUnknown = true;
        _checking = false;
        _error = '读取本地模型状态失败：$error。请重新检查后继续。';
      });
    }
  }


  Future<void> _tryAutoSendInitialMessage() async {
    final message = _pendingInitialUserMessage;
    if (message == null ||
        message.isEmpty ||
        _initialAutoSendStarted ||
        _initialAutoSendInProgress ||
        !mounted ||
        !_textRuntimeReady ||
        _statusUnknown ||
        _checking ||
        _sending ||
        _modelControlBusy) {
      return;
    }

    _initialAutoSendInProgress = true;
    try {
      // Contextual conversation selection/restoration must finish before the
      // first turn is submitted, otherwise a new context could bind to old history.
      await _conversationIdFuture;
      if (!mounted ||
          !_textRuntimeReady ||
          _contextualInitializationPending ||
          _contextRefInvalid ||
          _contextResolutionError != null ||
          _sending ||
          _modelControlBusy) {
        return;
      }

      _initialAutoSendStarted = true;
      _pendingInitialUserMessage = null;
      _inputController.value = TextEditingValue(
        text: message,
        selection: TextSelection.collapsed(offset: message.length),
      );
      await _send();
    } catch (error) {
      if (mounted) {
        setState(() => _error = '无法启动本次知识解读：$error');
      }
    } finally {
      _initialAutoSendInProgress = false;
    }
  }

  Future<void> _deleteCachedAttachments(Iterable<String?> paths) async {
    final candidates = paths
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
    if (candidates.isEmpty) return;

    try {
      final tempRoot = p.normalize((await getTemporaryDirectory()).absolute.path);
      for (final rawPath in candidates) {
        final normalizedPath = p.normalize(File(rawPath).absolute.path);
        if (!p.isWithin(tempRoot, normalizedPath)) continue;
        try {
          final file = File(normalizedPath);
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Cache cleanup is best-effort and must not mask the primary action.
        }
      }
    } catch (_) {
      // Temporary-directory lookup may fail during Activity teardown.
    }
  }

  Future<String?> _validateTonguePhoto(String path) async {
    final file = File(path);
    if (!await file.exists()) return '照片文件不存在，请重新拍摄。';
    final fileSize = await file.length();
    if (fileSize <= 0 || fileSize > 15 * 1024 * 1024) {
      return '照片文件无效或超过 15 MB，请重新拍摄。';
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return '照片文件无效，请重新拍摄。';

    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        // Check the encoded source dimensions before decoding. A target decode
        // may upscale small images, which must not let them pass the 480px gate.
        if (math.min(descriptor.width, descriptor.height) < 480) {
          return '照片分辨率不足。请靠近拍摄，确保舌体清晰且短边至少 480 像素。';
        }
        final codec = await descriptor.instantiateCodec(
          targetWidth: math.min(descriptor.width, 1600),
          targetHeight: math.min(descriptor.height, 1600),
        );
        try {
          final frame = await codec.getNextFrame();
          frame.image.dispose();
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    return null;
  }

  Future<void> _recoverLostImage() async {
    String? ownedPath;
    try {
      final path = await _imagePicker.retrieveLostImagePath();
      if (path == null || path.isEmpty) return;
      if (!mounted) {
        await _deleteCachedAttachments([path]);
        return;
      }
      final validationError = await _validateTonguePhoto(path);
      if (!mounted) {
        await _deleteCachedAttachments([path]);
        return;
      }
      if (validationError != null) {
        await _deleteCachedAttachments([path]);
        if (!mounted) return;
        setState(() => _error = validationError);
        return;
      }
      ownedPath = await _attachmentStore.importFile(path);
      // image_picker may leave an app-cache copy in the shared temp root.
      // The cleanup helper deletes only paths contained by that root; external
      // provider paths are left untouched.
      await _deleteCachedAttachments([path]);
      if (!mounted) {
        await _deleteCachedAttachments([ownedPath]);
        return;
      }
      final previousPath = _imagePath;
      setState(() {
        _imagePath = ownedPath;
                _error = null;
      });
      if (previousPath != null && previousPath != ownedPath) {
        unawaited(_deleteCachedAttachments([previousPath]));
      }
    } catch (error) {
      if (ownedPath != null) await _deleteCachedAttachments([ownedPath]);
      if (!mounted) return;
      setState(() => _error = '恢复照片失败：$error');
    } finally {
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }

  Future<void> _pickTonguePhoto() async {
    if (_attachmentBusy ||
        _modelControlBusy ||
        _sending ||
        _extracting) {
      return;
    }
    final fromGallery = await _showTonguePhotoSourceSheet();
    if (fromGallery == null) return;
    await _captureTonguePhoto(fromGallery: fromGallery);
  }

  Future<bool?> _showTonguePhotoSourceSheet() {
    final scheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      // ColorOS 上默认 bottom sheet 背景可能半透明，显式用不透明 surface 避免
      // 菜单文字与后方对话气泡重叠。
      backgroundColor: scheme.surface,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照'),
              onTap: () => Navigator.pop(sheetContext, false),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _captureTonguePhoto({required bool fromGallery}) async {
    setState(() {
      _attachmentBusy = true;
      _error = null;
    });

    String? photoPath;
    try {
      photoPath = fromGallery
          ? await _imagePicker.pickGalleryImagePath()
          : await _imagePicker.pickCameraImagePath();
      if (photoPath == null || photoPath.isEmpty) return;
      if (!mounted) {
        await _deleteCachedAttachments([photoPath]);
        return;
      }
      final validationError = await _validateTonguePhoto(photoPath);
      if (!mounted) {
        await _deleteCachedAttachments([photoPath]);
        return;
      }
      if (validationError != null) {
        await _deleteCachedAttachments([photoPath]);
        if (!mounted) return;
        setState(() => _error = validationError);
        return;
      }
      final ownedPath = await _attachmentStore.importFile(photoPath);
      // Remove only the picker-owned cache copy after the AI-owned copy is safe.
      // External gallery/provider paths are outside the app temp root and survive.
      await _deleteCachedAttachments([photoPath]);
      if (!mounted) {
        await _deleteCachedAttachments([ownedPath]);
        return;
      }
      final previousPath = _imagePath;
      setState(() {
        _imagePath = ownedPath;
                _error = null;
      });
      if (previousPath != null && previousPath != ownedPath) {
        unawaited(_deleteCachedAttachments([previousPath]));
      }
    } on PlatformException catch (error) {
      if (photoPath != null) {
        await _deleteCachedAttachments([photoPath]);
      }
      if (!mounted) return;
      setState(() => _error = error.message ?? '无法打开相机');
    } catch (error) {
      if (photoPath != null) {
        await _deleteCachedAttachments([photoPath]);
      }
      if (!mounted) return;
      setState(() => _error = '照片检查失败：$error');
    } finally {
      if (mounted) setState(() => _attachmentBusy = false);
    }
  }
  void _discardAttachment() {
    if (_attachmentBusy || _modelControlBusy || _sending) return;
    final path = _imagePath;
    setState(() {
      _imagePath = null;
      _error = null;
    });
    unawaited(_deleteCachedAttachments([path]));
  }

  Future<LocalAiModelStatus?> _readNativeStatus() async {
    try {
      return await _service.getStatus();
    } catch (_) {
      return null;
    }
  }



  Future<AiResolvedKnowledgeEntry> _resolveCurrentKnowledgeEntry() async {
    final reference = AiContextRef.fromMetadata(_activeContextRef);
    if (reference == null) {
      throw StateError('当前知识条目引用无效；已阻止提交。');
    }
    final resolution =
        await _contextResolutionGateway.resolve<AiResolvedKnowledgeEntry>(
      reference: reference,
      resolver: () =>
          AiContextResolver.resolveKnowledgeReference(ref: reference),
      referenceOf: (entry) => entry.ref,
    );
    if (!resolution.isResolved || resolution.value == null) {
      throw StateError(
        '当前知识条目无法按原始锚点重新解析（' +
            resolution.status.name.toUpperCase() +
            '）；未向模型提交过期或不完整资料。',
      );
    }
    return resolution.value!;
  }

  Future<AiCloudEmbeddingAppRetrieval?> _cloudEmbeddingRetrievalForTurn() async {
    final injected = widget.testCloudEmbeddingRetrieval;
    if (injected != null) return injected;
    if (LocalAiInterviewScreen.testDefaultEmbeddingTaskUnconfigured == true) {
      return null;
    }
    final existing = _cloudEmbeddingAppRetrieval;
    if (existing != null) return existing;
    if (_embeddingAppInitialization != null) return null;

    // Provisioning the fixed EmbeddingGemma asset and building its full index
    // are both deferred until after this turn's answer. This turn uses the
    // already-available classic retrieval path without waiting on either task.
    _embeddingAppInitializationPending = true;
    return null;
  }

  void _startEmbeddingIndexSetupAfterTurn() {
    final existing = _cloudEmbeddingAppRetrieval;
    if (existing != null) {
      existing.startPendingIndexBuild();
      return;
    }
    if (!_embeddingAppInitializationPending ||
        _embeddingAppInitialization != null) {
      return;
    }
    _embeddingAppInitializationPending = false;
    final future = _initializeEmbeddingIndexInBackground();
    _embeddingAppInitialization = future;
    unawaited(future.whenComplete(() {
      if (identical(_embeddingAppInitialization, future)) {
        _embeddingAppInitialization = null;
      }
    }));
  }

  Future<void> _initializeEmbeddingIndexInBackground() async {
    AiCloudEmbeddingAppRetrieval? created;
    try {
      created = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
        accessCoordinator: _aiRuntimeAccessCoordinator,
      );
      if (!mounted) {
        created?.dispose();
        return;
      }
      if (created == null) return;
      _cloudEmbeddingAppRetrieval = created;
      final indexReady = await created.prepareIndexForBackground();
      if (!mounted) {
        created.dispose();
        return;
      }
      if (!indexReady) {
        created.startPendingIndexBuild();
      }
    } on Object {
      // Index initialization is opportunistic and never blocks or interrupts
      // the current conversation. A subsequent user turn can retry setup.
      // Build status remains internal; the assistant UI stays unchanged.
    }
  }

  Future<AiCloudRerankerAppIntegration?> _cloudRerankerForTurn() async {
    // Production knowledge ranking is App-owned and deterministic. Ignore
    // legacy persisted Cloud Reranker rows; no third model or remote rerank
    // request is part of the fixed Local/Cloud model architecture.
    // The injected integration remains a narrow test seam only.
    return widget.testCloudRerankerAppIntegration;
  }

  static const Duration _routeDependencyTimeout =
      Duration(seconds: 8);

  /// Records which non-model dependency is holding the turn after ROUTE.
  /// Events contain only step names, timings and stable error codes; never
  /// user text, session facts, attachment content or provider credentials.
  Future<T> _awaitRouteDependency<T>({
    required AiTraceContext traceContext,
    required String step,
    required Future<T> Function() operation,
  }) async {
    final stopwatch = Stopwatch()..start();
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.route,
      status: AiTraceStatus.notStarted,
      route: 'route_dependency:$step:start',
    );
    try {
      final result = await operation().timeout(_routeDependencyTimeout);
      stopwatch.stop();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        durationMs: stopwatch.elapsedMilliseconds,
        route: 'route_dependency:$step:completed',
      );
      return result;
    } on TimeoutException {
      stopwatch.stop();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        durationMs: stopwatch.elapsedMilliseconds,
        route: 'route_dependency:$step:timeout',
        errorCode: 'AI_ROUTE_DEPENDENCY_TIMEOUT',
      );
      rethrow;
    } on Object {
      stopwatch.stop();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        durationMs: stopwatch.elapsedMilliseconds,
        route: 'route_dependency:$step:failed',
        errorCode: 'AI_ROUTE_DEPENDENCY_FAILED',
      );
      rethrow;
    }
  }

  Future<AssistantKnowledgeContextResult> _retrieveKnowledgeWithTrace(
    String query, {
    required AiTraceContext traceContext,
    String? embeddingQuery,
    bool includeMedicalCases = false,
  }) async {
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.route,
      status: AiTraceStatus.notStarted,
      route: 'knowledge_retrieval:entered',
    );
    final stopwatch = Stopwatch()..start();
    CandidateEvidenceBatch? embeddingBatch;
    String? embeddingRequestId;
    // Observability only: reads objects already computed above. Never built
    // while TRACE is disabled so no overhead is added to normal QA.
    AiEvidenceTrace? retrievalFailureTrace() =>
        traceContext.enabled && _traceRecorder.isEnabled
            ? AiEvidenceTrace.retrieval(
                embeddingRequestId: embeddingRequestId,
                embeddingBatch: embeddingBatch,
              )
            : null;
    try {
      AiCloudRerankerAppIntegration? cloudReranker;
      final userText = embeddingQuery?.trim();
      if (userText != null &&
          userText.isNotEmpty &&
          AssistantKnowledgeContextBuilder.shouldRetrieveForQuery(query)) {
        try {
          final cloudRetrieval = await _cloudEmbeddingRetrievalForTurn();
          if (cloudRetrieval != null) {
            final requestId =
                'embedding-${DateTime.now().toUtc().microsecondsSinceEpoch}';
            embeddingRequestId = requestId;
            embeddingBatch = await cloudRetrieval.retrieveIfConfigured(
              requestId: requestId,
              originalQuery: query.trim(),
              // This is deliberately the current user-authored turn only.
              // Never pass the history-enriched query, attachments, App tool
              // output, or session state to the selected Embedding runtime.
              embeddingQuery: userText,
              queryId: 'embedding-query',
            );
          }
        } on Object catch (error) {
          stopwatch.stop();
          final errorCode = error is AiCloudEmbeddingAppRetrievalException
              ? error.code
              : 'AI_EMBEDDING_RETRIEVAL_FAILED';
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.retrieval,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            errorCode: errorCode,
            evidenceTrace: retrievalFailureTrace(),
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.route,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            route: 'knowledge_retrieval:failed',
            errorCode: errorCode,
          );
          return AssistantKnowledgeContextResult(
            text: '',
            status: AssistantKnowledgeRetrievalStatus.failed,
            failureMessage: 'AI_EMBEDDING_FAILED:$errorCode',
          );
        }
        try {
          cloudReranker = await _cloudRerankerForTurn();
        } on AiCloudRerankerAppIntegrationException catch (error) {
          stopwatch.stop();
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.retrieval,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            errorCode: error.code,
            evidenceTrace: retrievalFailureTrace(),
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.route,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            route: 'knowledge_retrieval:failed',
            errorCode: error.code,
          );
          return AssistantKnowledgeContextResult(
            text: '',
            status: AssistantKnowledgeRetrievalStatus.failed,
            failureMessage: 'AI_CLOUD_RERANKER_FAILED:${error.code}',
          );
        } on Object {
          stopwatch.stop();
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.retrieval,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            errorCode: 'AI_CLOUD_RERANKER_SETUP_FAILED',
            evidenceTrace: retrievalFailureTrace(),
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.route,
            status: AiTraceStatus.failed,
            durationMs: stopwatch.elapsedMilliseconds,
            route: 'knowledge_retrieval:failed',
            errorCode: 'AI_CLOUD_RERANKER_SETUP_FAILED',
          );
          return const AssistantKnowledgeContextResult(
            text: '',
            status: AssistantKnowledgeRetrievalStatus.failed,
            failureMessage:
                'AI_CLOUD_RERANKER_FAILED:AI_CLOUD_RERANKER_SETUP_FAILED',
          );
        }
      }

      final builtResult =
          await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
        query,
        includeMedicalCases: includeMedicalCases,
        embeddingBatch: embeddingBatch,
        rerankerQuery: userText,
        cloudReranker: cloudReranker,
      );
      final isRerankerFailure = builtResult.failureMessage
              ?.startsWith('AI_CLOUD_RERANKER_FAILED:') ==
          true;
      final result = embeddingBatch != null &&
              builtResult.status == AssistantKnowledgeRetrievalStatus.failed &&
              !isRerankerFailure
          ? AssistantKnowledgeContextResult(
              text: builtResult.text,
              sources: builtResult.sources,
              status: builtResult.status,
              failureMessage:
                  'AI_EMBEDDING_FAILED:${builtResult.failureMessage ?? 'CONTEXT_BUILD_FAILED'}',
              knownEvidenceIds: builtResult.knownEvidenceIds,
              rankedEvidence: builtResult.rankedEvidence,
              rankedEvidenceSet: builtResult.rankedEvidenceSet,
              candidateSnapshot: builtResult.candidateSnapshot,
              sourceResolution: builtResult.sourceResolution,
              budgetKeptEvidenceIds: builtResult.budgetKeptEvidenceIds,
            )
          : builtResult;
      stopwatch.stop();
      final failed =
          result.status == AssistantKnowledgeRetrievalStatus.failed;
      final retrievalEvidenceTrace =
          traceContext.enabled && _traceRecorder.isEnabled
              ? AiEvidenceTrace.retrieval(
                  embeddingRequestId: embeddingRequestId,
                  embeddingBatch: embeddingBatch,
                  result: result,
                )
              : null;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.retrieval,
        status: failed ? AiTraceStatus.failed : AiTraceStatus.succeeded,
        durationMs: stopwatch.elapsedMilliseconds,
        sourceIds: result.sourceIds,
        errorCode: failed
            ? 'RETRIEVAL_FAILED'
            : result.status == AssistantKnowledgeRetrievalStatus.partial
                ? 'RETRIEVAL_PARTIAL'
                : null,
        evidenceTrace: retrievalEvidenceTrace,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: failed ? AiTraceStatus.failed : AiTraceStatus.succeeded,
        durationMs: stopwatch.elapsedMilliseconds,
        route: 'knowledge_retrieval:completed',
        errorCode: failed ? 'RETRIEVAL_FAILED' : null,
      );
      return result;
    } catch (_) {
      stopwatch.stop();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.retrieval,
        status: AiTraceStatus.failed,
        durationMs: stopwatch.elapsedMilliseconds,
        errorCode: 'RETRIEVAL_FAILED',
        evidenceTrace: retrievalFailureTrace(),
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        durationMs: stopwatch.elapsedMilliseconds,
        route: 'knowledge_retrieval:failed',
        errorCode: 'RETRIEVAL_FAILED',
      );
      rethrow;
    }
  }

  Future<SessionStateSnapshot> _buildSessionStateSnapshot(
    int conversationId, {
    required AiTraceContext traceContext,
  }) async {
    SessionStateSnapshot snapshot;
    try {
      final fetchedMessages = await _awaitRouteDependency(
        traceContext: traceContext,
        step: 'session_state_transcript',
        operation: () => _conversationStore.getAssistantMessagesForSessionState(
          conversationId: conversationId,
          limit: SessionStateSnapshotBuilder.maxSessionMessages + 1,
        ),
      );
      final olderMessagesOmitted = fetchedMessages.length >
          SessionStateSnapshotBuilder.maxSessionMessages;
      final messages = olderMessagesOmitted
          ? fetchedMessages.sublist(
              fetchedMessages.length -
                  SessionStateSnapshotBuilder.maxSessionMessages,
            )
          : fetchedMessages;
      TcmInterviewTaskState? taskState;
      var taskStateReadFailed = false;
      try {
        taskState = await _awaitRouteDependency(
          traceContext: traceContext,
          step: 'session_state_task',
          operation: () => _conversationStore.getTcmInterviewTaskState(
            conversationId: conversationId,
          ),
        );
      } catch (_) {
        taskStateReadFailed = true;
      }
      final built = SessionStateSnapshotBuilder.build(
        sessionId: conversationId,
        messages: messages,
        taskState: taskState,
        taskOwnerSessionId: taskState == null ? null : conversationId,
        olderMessagesOmitted: olderMessagesOmitted,
      );
      snapshot = taskStateReadFailed
          ? SessionStateSnapshot(
              sessionId: built.sessionId,
              revision: built.revision,
              status: SessionStateStatus.partial,
              facts: built.facts,
              evidenceReferences: built.evidenceReferences,
              activeTaskId: built.activeTaskId,
              omittedUserMessageCount: built.omittedUserMessageCount,
              diagnostics: [...built.diagnostics, 'TCM_TASK_STATE_READ_FAILED'],
            )
          : built;
    } catch (_) {
      snapshot = SessionStateSnapshot(
        sessionId: conversationId,
        revision: 'UNKNOWN',
        status: SessionStateStatus.unknown,
        facts: const [],
        evidenceReferences: const [],
        diagnostics: const ['SESSION_STATE_READ_FAILED'],
      );
    }
    return snapshot;
  }

  Future<ReasoningResponseDecodeResult> _dispatchCloudTextReasoning({
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required SessionStateSnapshot? sessionState,
  }) async {
    final testDispatcher = widget.testCloudTextReasoningDispatcher;
    if (testDispatcher != null) {
      return testDispatcher(
        request: request,
        knowledge: knowledge,
        roleContext: roleContext,
        sessionState: sessionState,
      );
    }
    final coordinator = _aiRuntimeAccessCoordinator;
    if (coordinator == null) {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_ACCESS_COORDINATOR_UNAVAILABLE',
      );
    }
    var runtime = _cloudReasoningAppRuntime;
    if (runtime == null) {
      runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: coordinator,
      );
      if (!mounted) {
        runtime?.dispose();
        throw StateError('AI_CLOUD_SCREEN_DISPOSED');
      }
      if (runtime == null) {
        throw const AiCloudReasoningAppRuntimeException(
          'AI_CLOUD_TEXT_SELECTION_CHANGED',
        );
      }
      _cloudReasoningAppRuntime = runtime;
    }
    final result = await runtime.dispatchText(
      reasoningRequest: request,
      knowledge: knowledge,
      roleContext: roleContext,
      sessionState: sessionState,
    );
    return result.decoded;
  }

  Future<bool> _hasCloudMediaTaskSelection(AiTaskKind taskKind) async {
    final testResolver = widget.testCloudMediaTaskSelection;
    if (testResolver != null) return testResolver(taskKind);
    final testDefault = LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection;
    if (testDefault != null) return testDefault;
    if (taskKind != AiTaskKind.imageUnderstanding) {
      throw ArgumentError('AI_CLOUD_MEDIA_TASK_KIND_UNSUPPORTED');
    }

    // Cloud image input inherits the single primary Cloud text model.
    // The assistant no longer exposes an audio-input route.
    final repository = AiModelConfigRepository();
    final textSelection =
        await repository.getTaskSelection(AiTaskKind.textReasoning);
    if (textSelection?.selectionMode != AiTaskModelSelectionMode.explicit) {
      return false;
    }
    final id = textSelection!.modelConfigId;
    if (id == null || id.trim().isEmpty) return false;
    final model = await repository.getModelConfig(id);
    if (model == null ||
        !model.enabled ||
        model.runtimeKind != AiRuntimeKind.cloud ||
        model.providerId == null ||
        model.providerId!.trim().isEmpty) {
      return false;
    }
    final provider = await repository.getProvider(model.providerId!);
    // Only the registered Cloud Image adapter can expose image attachments.
    return provider != null &&
        provider.enabled &&
        provider.protocolAdapterId == 'openai-responses' &&
        model.apiProtocolId == 'openai-responses-v1';
  }

  Future<void> _refreshCloudMediaTaskSelections() async {
    final revision = ++_cloudMediaSelectionRevision;
    try {
      final selected = await _hasCloudMediaTaskSelection(
        AiTaskKind.imageUnderstanding,
      );
      if (!mounted || revision != _cloudMediaSelectionRevision) return;
      setState(() => _cloudImageTaskSelected = selected);
    } catch (_) {
      // A media configuration read failure must not block ordinary Text/Local
      // readiness. The send path re-reads the selected task and fails closed.
      if (!mounted || revision != _cloudMediaSelectionRevision) return;
      setState(() => _cloudImageTaskSelected = false);
    }
  }

  String? _cloudImageMimeType(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  Future<_AssistantTurnResponse> _dispatchCloudMediaAttachment({
    required String text,
    required String attachmentPath,
    required ReasoningAttachmentType attachmentType,
    required String requestUserText,
    required int conversationId,
    required AssistantMode mode,
    required AiTraceContext traceContext,
  }) async {
    // The assistant supports image attachments only; audio is explicitly disabled.
    if (attachmentType != ReasoningAttachmentType.image) {
      throw StateError('AI_AUDIO_INPUT_DISABLED');
    }
    final requestId = _newReasoningRequestId(traceContext.traceId);
    final reasoningLedger = AssistantReasoningTurnLedger(_conversationStore);
    final startStatus = await reasoningLedger.begin(
      conversationId: conversationId,
      requestId: requestId,
      mode: mode.name,
      userText: requestUserText,
    );
    if (startStatus != AssistantReasoningTurnStartStatus.started) {
      throw StateError('REASONING_TURN_NOT_STARTED');
    }

    var cloudRequestMayBePending = false;
    try {
      final bytes = await File(attachmentPath).readAsBytes();
      final mimeType = _cloudImageMimeType(bytes);
      if (mimeType == null) {
        throw ArgumentError('AI_CLOUD_IMAGE_FORMAT_UNSUPPORTED');
      }
      final imageRequest = AiCloudImageRequest(
        prompt: requestUserText,
        imageBytes: bytes,
        mimeType: mimeType,
      );
      String content;
      final dispatcher = widget.testCloudImageAttachmentDispatcher;
      if (dispatcher != null) {
        cloudRequestMayBePending = true;
        content = (await dispatcher(imageRequest)).content;
      } else {
        final coordinator = _aiRuntimeAccessCoordinator;
        if (coordinator == null) {
          throw const AiCloudImageAppRuntimeException(
            'AI_CLOUD_ACCESS_COORDINATOR_UNAVAILABLE',
          );
        }
        final runtime = await AiCloudImageAppRuntime.create(
          accessCoordinator: coordinator,
        );
        try {
          cloudRequestMayBePending = true;
          content = (await runtime.dispatchImage(imageRequest)).content;
        } finally {
          runtime.dispose();
        }
      }
      if (content.trim().isEmpty) {
        throw StateError('AI_CLOUD_MEDIA_EMPTY_OUTPUT');
      }
      await reasoningLedger.recordTerminal(
        conversationId: conversationId,
        requestId: requestId,
        status: AssistantReasoningTurnStatus.finalized,
        answerText: content,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'cloud_image_understanding',
        mode: mode.name,
      );
      return _AssistantTurnResponse(
        text: content,
        nativeInferenceStatus: AiTraceStatus.notStarted,
        protocolValidated: true,
        reasoningRequestId: requestId,
        knowledgeStatus: 'CLOUD_IMAGE_UNDERSTANDING',
      );
    } catch (error) {
      final ambiguous = cloudRequestMayBePending &&
          _cloudReasoningFailureIsAmbiguous(error);
      try {
        await reasoningLedger.recordTerminal(
          conversationId: conversationId,
          requestId: requestId,
          status: ambiguous
              ? AssistantReasoningTurnStatus.unknown
              : AssistantReasoningTurnStatus.rejected,
          failureCode: _cloudReasoningFailureCode(error) ??
              (ambiguous
                  ? 'AI_CLOUD_MEDIA_COMPLETION_UNKNOWN'
                  : 'AI_CLOUD_MEDIA_REJECTED'),
        );
      } catch (_) {}
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: ambiguous ? AiTraceStatus.unknown : AiTraceStatus.failed,
        route: 'cloud_image_understanding',
        mode: mode.name,
        errorCode:
            _cloudReasoningFailureCode(error) ?? 'AI_CLOUD_MEDIA_DISPATCH_FAILED',
      );
      rethrow;
    }
  }

  Future<_AssistantTurnResponse> _sendTextWithKnowledgeContext(
    String text, {
    required int conversationId,
    required AssistantMode mode,
    required AiTraceContext traceContext,
    String? retrievalQuery,
    String? attachmentPath,
    ReasoningAttachmentType? attachmentType,
    bool cloudMediaTaskSelected = false,
    List<ReasoningExecutionResult> executionResults = const [],
  }) async {
    if (attachmentType == ReasoningAttachmentType.audio) {
      throw StateError('AI_AUDIO_INPUT_DISABLED');
    }
    if (_cloudTextSelected && attachmentType != null && !cloudMediaTaskSelected) {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_TEXT_ATTACHMENT_UNSUPPORTED',
      );
    }
    if ((attachmentPath == null) != (attachmentType == null)) {
      throw ArgumentError('REASONING_ATTACHMENT_PATH_TYPE_MISMATCH');
    }
    final attachmentPromptGenerated = attachmentType != null && text.trim().isEmpty;
    final requestUserText = attachmentPromptGenerated
        ? '【App附件任务（用户未提供文字）】请描述照片中可直接观察到的信息。'
        : text.trim();
    if (cloudMediaTaskSelected && attachmentPath != null && attachmentType != null) {
      return _dispatchCloudMediaAttachment(
        text: text,
        attachmentPath: attachmentPath,
        attachmentType: attachmentType,
        requestUserText: requestUserText,
        conversationId: conversationId,
        mode: mode,
        traceContext: traceContext,
      );
    }
    final traceId = traceContext.traceId;
    final sessionStateSnapshot = await _buildSessionStateSnapshot(
      conversationId,
      traceContext: traceContext,
    );
    final sessionStateContext = SessionStateSnapshotPromptFormatter.format(
      sessionStateSnapshot,
      expectedSessionId: conversationId,
    );
    final contextualEntry = widget.resolveContextualKnowledgeEntry
        ? await _awaitRouteDependency(
            traceContext: traceContext,
            step: 'contextual_entry',
            operation: _resolveCurrentKnowledgeEntry,
          )
        : null;
    Future<_AssistantTurnResponse> sendStructuredAnswer(
      AssistantKnowledgeContextResult knowledge, {
      required AssistantMode answerMode,
      required String roleContext,
      required bool modeNeutral,
      String? requestIdOverride,
      bool requiredContext = false,
      List<ReasoningExecutionResult> executionResults = const [],
    }) async {
      final requestId = requestIdOverride ?? _newReasoningRequestId(traceId);
      final request = ReasoningKnowledgeAnswerAdapter.createRequest(
        requestId: requestId,
        sessionId: conversationId,
        userText: requestUserText,
        mode: answerMode.name,
        sessionState: sessionStateSnapshot,
        knowledge: knowledge,
        executionResults: executionResults,
        attachmentType: attachmentType,
        attachmentPromptGenerated: attachmentPromptGenerated,
      );
      final supplementalContext =
          ReasoningRequestPromptFormatter.formatSupplementalContext(
        request,
        schemaConstrained: true,
      );
      const evidencePresentationBoundary =
          '资料边界：以下仅为 App 本轮候选检索资料，不代表证据充分或结论正确。';
      final attachmentInstructions =
          ReasoningRequestPromptFormatter.attachmentInstructionsFor(
        attachmentType,
      );
      final guardedContext = [
        evidencePresentationBoundary,
        if (attachmentInstructions.isNotEmpty) attachmentInstructions,
        roleContext,
      ].join('\n');
      // Observability only: evidence_trace payloads are constructed only while
      // TRACE is explicitly enabled, from objects already computed for QA.
      final collectEvidenceTrace =
          traceContext.enabled && _traceRecorder.isEnabled;
      final modeLabel = switch (answerMode) {
        AssistantMode.automatic => '通用助手',
        AssistantMode.consultation => '问诊助手',
        AssistantMode.learning => '学习助手',
        AssistantMode.tools => '工具助手',
        AssistantMode.metaphysics => '玄学助手',
      };
      final reasoningLedger = AssistantReasoningTurnLedger(_conversationStore);
      final useCloudText = _cloudTextSelected && attachmentType == null;
      var nativeRequestMayBePending = false;
      var nativeFinalizeConfirmed = false;
      var cloudRequestMayBePending = false;
      var cloudResponseReceived = false;
      var cloudProtocolRejected = false;
      LocalAiHistoryBudgetState? pendingHistoryBudgetState;
      int? pendingHistoryKeptTurns;
      String? cloudFailureCode;
      String? validatedAnswer;
      List<String> validatedSourceIds = const [];
      try {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.contextAssembly,
          status: AiTraceStatus.succeeded,
          route: modeNeutral ? 'mode_neutral_reasoning_context' : 'learning_reasoning_context',
          mode: answerMode.name,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.modelInput,
          status: AiTraceStatus.succeeded,
          route: modeNeutral ? 'mode_neutral_reasoning_request' : 'learning_reasoning_request',
          mode: answerMode.name,
          evidenceTrace: collectEvidenceTrace
              ? AiEvidenceTrace.modelInput(
                  reasoningRequestId: requestId,
                  request: request,
                  contextStatistics: AiEvidenceContextStatistics(
                    guardedContextCharacters: guardedContext.length,
                    supplementalContextCharacters: supplementalContext.length,
                    sessionStateContextCharacters: sessionStateContext.length,
                  ),
                )
              : null,
        );
        final startStatus = await reasoningLedger.begin(
          conversationId: conversationId,
          requestId: requestId,
          mode: answerMode.name,
          userText: requestUserText,
        );
        if (startStatus != AssistantReasoningTurnStartStatus.started) {
          throw StateError('REASONING_TURN_DUPLICATE_OR_CONFLICT:$startStatus');
        }
        Future<LocalAiReasoningPendingReply> invokeReasoning() {
          if (attachmentPath != null) {
            final selectedAttachmentType = attachmentType!.name;
            return traceId == null
                ? _service.sendReasoningAttachmentMessage(
                    requestUserText,
                    attachmentType: selectedAttachmentType,
                    path: attachmentPath,
                    conversationId: conversationId,
                    requestId: requestId,
                    context: guardedContext,
                    reasoningContext: supplementalContext,
                    sessionStateContext: sessionStateContext,
                    sessionStateConversationId: conversationId,
                    allowActionProposal: request.allowedCapabilityIds.isNotEmpty,
                  )
                : _service.sendReasoningAttachmentMessageWithTrace(
                    requestUserText,
                    attachmentType: selectedAttachmentType,
                    path: attachmentPath,
                    conversationId: conversationId,
                    requestId: requestId,
                    context: guardedContext,
                    reasoningContext: supplementalContext,
                    traceId: traceId,
                    sessionStateContext: sessionStateContext,
                    sessionStateConversationId: conversationId,
                    allowActionProposal: request.allowedCapabilityIds.isNotEmpty,
                  );
          }
          return traceId == null
              ? _service.sendReasoningMessage(
                  requestUserText,
                  conversationId: conversationId,
                  requestId: requestId,
                  context: guardedContext,
                  reasoningContext: supplementalContext,
                  sessionStateContext: sessionStateContext,
                  sessionStateConversationId: conversationId,
                  allowActionProposal: request.allowedCapabilityIds.isNotEmpty,
                  requiredContext: requiredContext,
                )
              : _service.sendReasoningMessageWithTrace(
                  requestUserText,
                  conversationId: conversationId,
                  requestId: requestId,
                  context: guardedContext,
                  reasoningContext: supplementalContext,
                  traceId: traceId,
                  sessionStateContext: sessionStateContext,
                  sessionStateConversationId: conversationId,
                  allowActionProposal: request.allowedCapabilityIds.isNotEmpty,
                  requiredContext: requiredContext,
                );
        }

        late final ReasoningKnowledgeAnswerResult decoded;
        if (useCloudText) {
          cloudRequestMayBePending = true;
          final cloudDecoded = await _dispatchCloudTextReasoning(
            request: request,
            knowledge: knowledge,
            roleContext: guardedContext,
            sessionState: sessionStateSnapshot,
          );
          cloudResponseReceived = true;
          cloudRequestMayBePending = false;
          decoded = ReasoningKnowledgeAnswerAdapter.resolveDecodedConversationAnswer(
            decoded: cloudDecoded,
            request: request,
            knowledge: knowledge,
            requireEvidenceForAnswer:
                modeNeutral ? request.rankedEvidence.isNotEmpty : true,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.dispatch,
            status: AiTraceStatus.succeeded,
            route: 'cloud_text_reasoning',
            mode: answerMode.name,
          );
        } else {
          nativeRequestMayBePending = true;
          final nativeCallWatch = Stopwatch()..start();
          final pending = await invokeReasoning();
          pendingHistoryBudgetState = pending.historyBudgetState;
          pendingHistoryKeptTurns = pending.historyKeptTurns;
          nativeCallWatch.stop();
          // Channel round-trip only: Native queue wait + prompt build +
          // generation + response envelope. Decode/finalize stay outside this
          // duration so MODEL_INPUT→NATIVE_INFERENCE can be split honestly.
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.dispatch,
            status: AiTraceStatus.succeeded,
            durationMs: nativeCallWatch.elapsedMilliseconds,
            route: 'native_reasoning_channel',
            mode: answerMode.name,
            backend: pending.backend,
          );
          decoded = modeNeutral
              ? ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
                  raw: pending.reply,
                  request: request,
                  knowledge: knowledge,
                  generationBoundary: pending.generationBoundary,
                )
              : ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
                  raw: pending.reply,
                  request: request,
                  knowledge: knowledge,
                  generationBoundary: pending.generationBoundary,
                );
        }
        if (!decoded.isUsable) {
          cloudProtocolRejected = useCloudText;
          cloudFailureCode = decoded.failureCode ?? 'REASONING_RESPONSE_REJECTED';
          if (!useCloudText) {
            await _service.rejectReasoningTurn(
              conversationId: conversationId,
              requestId: requestId,
            );
          }
          nativeRequestMayBePending = false;
          cloudRequestMayBePending = false;
          final failureCode = decoded.failureCode ?? 'REASONING_RESPONSE_REJECTED';
          final rejectionWrite = await reasoningLedger.recordTerminal(
            conversationId: conversationId,
            requestId: requestId,
            status: AssistantReasoningTurnStatus.rejected,
            failureCode: failureCode,
          );
          if (rejectionWrite != AssistantReasoningTurnTerminalWriteStatus.recorded &&
              rejectionWrite != AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
            throw StateError('REASONING_TURN_REJECTION_NOT_PERSISTED:$rejectionWrite');
          }
          final failureCategory =
              ReasoningKnowledgeAnswerAdapter.failureCategory(failureCode);
          final rejectionMessage =
              failureCode ==
                  ReasoningKnowledgeAnswerAdapter.truncatedAtOutputCapCode
              ? '本轮$modeLabel回复在本地模型输出上限处被截断，不是完整回答，已拒绝并丢弃；'
                    '未写入成功历史。可以缩短问题或减少本轮附带资料后重新发送。'
              : failureCode == ReasoningKnowledgeAnswerAdapter.emptyModelResponseCode
              ? '本轮$modeLabel模型没有返回可解析的结构化内容，已拒绝并丢弃；'
                    '未写入成功历史。可以重新发送。'
              : switch (failureCategory) {
                  ReasoningFailureCategory.jsonParse =>
                    '本轮$modeLabel回复不是合法完整的 JSON，已拒绝并丢弃；'
                        '未写入成功历史。可以重新发送。',
                  ReasoningFailureCategory.schema =>
                    '本轮$modeLabel回复不符合结构化协议字段或内容要求，已拒绝并丢弃；'
                        '未写入成功历史。可以补充信息后重新发送。',
                  ReasoningFailureCategory.evidence =>
                    '本轮$modeLabel回复的证据引用或证据支持不符合要求'
                        '（引用缺失、超出本轮允许集合，或包含证据未支持的声明/归属），已拒绝并丢弃；'
                        '未写入成功历史。可以补充信息或重新检索后发送。',
                  ReasoningFailureCategory.internalProtocolBinding =>
                    '本轮$modeLabel回复触发内部协议绑定校验失败，已拒绝并丢弃；'
                        '未写入成功历史。请重新开始对话或重启应用后再试。',
                };
          return _AssistantTurnResponse(
            text: rejectionMessage,
            knowledgeStatus: 'PROTOCOL_REJECTED',
            nativeInferenceStatus:
                useCloudText ? AiTraceStatus.notStarted : AiTraceStatus.succeeded,
            protocolValidated: false,
            protocolFailureCode: failureCode,
            reasoningRequestId: requestId,
            historyBudgetState: pendingHistoryBudgetState,
            historyKeptTurns: pendingHistoryKeptTurns,
            modelOutputEvidenceTrace: collectEvidenceTrace
                ? AiEvidenceTrace.modelOutput(
                    reasoningRequestId: requestId,
                    result: decoded,
                  )
                : null,
            adapterResultEvidenceTrace: collectEvidenceTrace
                ? AiEvidenceTrace.adapterResult(
                    reasoningRequestId: requestId,
                    result: decoded,
                  )
                : null,
          );
        }
        validatedAnswer = decoded.answerText;
        validatedSourceIds = decoded.sourceIds;
        if (!useCloudText) {
          await _service.finalizeReasoningTurn(
            conversationId: conversationId,
            requestId: requestId,
            validatedAnswer: decoded.answerText,
          );
          nativeFinalizeConfirmed = true;
        }
        nativeRequestMayBePending = false;
        cloudRequestMayBePending = false;
        final finalizedWrite = await reasoningLedger.recordTerminal(
          conversationId: conversationId,
          requestId: requestId,
          status: AssistantReasoningTurnStatus.finalized,
          answerText: decoded.answerText,
          sourceIds: decoded.sourceIds,
        );
        if (finalizedWrite != AssistantReasoningTurnTerminalWriteStatus.recorded &&
            finalizedWrite != AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
          throw StateError('REASONING_TURN_FINALIZATION_NOT_PERSISTED:$finalizedWrite');
        }
        return _AssistantTurnResponse(
          text: decoded.answerText,
          sourceIds: decoded.sourceIds,
          knowledgeStatus: knowledge.statusLabel,
          nativeInferenceStatus:
              useCloudText ? AiTraceStatus.notStarted : AiTraceStatus.succeeded,
          reasoningRequestId: requestId,
          historyBudgetState: pendingHistoryBudgetState,
          historyKeptTurns: pendingHistoryKeptTurns,
          modelOutputEvidenceTrace: collectEvidenceTrace
              ? AiEvidenceTrace.modelOutput(
                  reasoningRequestId: requestId,
                  result: decoded,
                )
              : null,
          adapterResultEvidenceTrace: collectEvidenceTrace
              ? AiEvidenceTrace.adapterResult(
                  reasoningRequestId: requestId,
                  result: decoded,
                )
              : null,
        );
      } catch (error, stackTrace) {
        if (useCloudText && cloudResponseReceived && validatedAnswer != null) {
          // The Cloud reply is already validated. Retry only its durable
          // acknowledgement; never dispatch the inference request again.
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.finalized,
              answerText: validatedAnswer,
              sourceIds: validatedSourceIds,
            );
          } catch (_) {}
        } else if (useCloudText && cloudResponseReceived && cloudProtocolRejected) {
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.rejected,
              failureCode: cloudFailureCode ?? 'REASONING_RESPONSE_REJECTED',
            );
          } catch (_) {}
        } else if (useCloudText && cloudRequestMayBePending &&
            _cloudReasoningFailureIsAmbiguous(error)) {
          // Transport completion is ambiguous. Preserve UNKNOWN and do not
          // retry, replay, or fall back to another Provider or Local model.
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.unknown,
              failureCode: _cloudReasoningFailureCode(error) ??
                  'AI_CLOUD_COMPLETION_ACK_UNKNOWN',
            );
          } catch (_) {}
        } else if (useCloudText) {
          final failureCode =
              _cloudReasoningFailureCode(error) ?? 'AI_CLOUD_RUNTIME_NOT_STARTED';
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.rejected,
              failureCode: failureCode,
            );
          } catch (_) {}
        } else if (nativeFinalizeConfirmed && validatedAnswer != null) {
          // Native committed the validated turn. Retry only the durable SQLite
          // acknowledgement; never invoke inference again.
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.finalized,
              answerText: validatedAnswer,
              sourceIds: validatedSourceIds,
            );
          } catch (_) {
            // The pending durable claim will be reconciled conservatively on
            // the next history restore if SQLite remains unavailable.
          }
        } else if (nativeRequestMayBePending && isLocalAiInputBudgetRejection(error)) {
          // Native raised the exact-tokenizer budget rejection before any
          // LiteRT-LM Conversation was touched. The request was never
          // dispatched, so the terminal state is REJECTED with the explicit
          // Native code; never poll a Native pending turn that does not exist
          // and never record an execution-state UNKNOWN.
          nativeRequestMayBePending = false;
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.rejected,
              failureCode: localAiInputBudgetFailureCode(
                error as PlatformException,
              ),
            );
          } catch (_) {}
        } else if (nativeRequestMayBePending) {
          try {
            await _service.rejectReasoningTurn(
              conversationId: conversationId,
              requestId: requestId,
            );
            nativeRequestMayBePending = false;
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: requestId,
              status: AssistantReasoningTurnStatus.rejected,
              failureCode: 'NATIVE_REJECTED_AFTER_REQUEST_ERROR',
            );
          } catch (_) {
            // Native may have committed before its acknowledgement was lost.
            // Preserve UNKNOWN; never replay inference.
            try {
              await reasoningLedger.recordTerminal(
                conversationId: conversationId,
                requestId: requestId,
                status: AssistantReasoningTurnStatus.unknown,
                failureCode: 'NATIVE_COMPLETION_ACK_UNKNOWN',
              );
            } catch (_) {}
          }
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
    }

    Future<_AssistantTurnResponse> sendToolResultAnswer(
      AssistantKnowledgeContextResult knowledge, {
      required AssistantMode answerMode,
      required bool modeNeutral,
    }) {
      final resultKnowledge = ToolResultReasoningProjection.withEvidencePointers(
        knowledge: knowledge,
        executionResults: executionResults,
      );
      final knowledgeText = resultKnowledge.modelContextText;
      final roleContext = '当前角色：${answerMode.label}。\n'
          '本轮用户要的是对 App 已执行并返回的工具结果的解释，不是执行流程汇报。'
          '只基于本轮 executionResults 中实际返回的结构化结果和 rankedEvidence 中 App 提供的来源解释；'
          '不要复述工具名称、内部能力标识、执行状态枚举、内部参数键名、执行过程、来源标识或系统/元数据说明。'
          '请直接说明实际输入值、关键输出、字段含义、字段间关系与结果口径；明确区分 App 确定性计算与 AI 归纳；缺失字段标记 MISSING。'
          '不得提出动作提案、不得重算、不得自动重试、不得篡改或补造字段。'
          '引用资料时只能引用本轮 rankedEvidence 给出的证据编号；不要在回答正文输出任何内部编号或系统说明。\n'
          '${knowledgeText.isEmpty ? '' : '以下为候选本地资料；只依据资料明确记载内容解释，未覆盖信息说明未知，不得补造。\n$knowledgeText'}';
      return sendStructuredAnswer(
        resultKnowledge,
        answerMode: answerMode,
        roleContext: roleContext,
        modeNeutral: modeNeutral,
        executionResults: executionResults,
      );
    }

    Future<_AssistantTurnResponse> sendStructuredLearning(
      AssistantKnowledgeContextResult knowledge, {
      String? requestIdOverride,
      bool requiredContext = false,
    }) {
      final knowledgeText = knowledge.modelContextText;
      final roleContext = '当前角色：学习助手。\n'
          '${AssistantMode.learning.promptHint}\n'
          '${knowledgeText.isEmpty ? '本轮未提供可用的本地检索资料；不得编造原文或出处。' : '以下为本轮实际提供的本地知识资料摘录；只解释资料明确覆盖的内容，未覆盖信息应说明未知。\n$knowledgeText'}';
      return sendStructuredAnswer(
        knowledge,
        answerMode: AssistantMode.learning,
        roleContext: roleContext,
        modeNeutral: false,
        requestIdOverride: requestIdOverride,
        requiredContext: requiredContext,
      );
    }

    LocalAiHistoryBudgetState? toolsHistoryBudgetState;
    int? toolsHistoryKeptTurns;

    Future<_AssistantTurnResponse> sendStructuredToolsInner(
      AssistantKnowledgeContextResult knowledge,
    ) async {
      if (_cloudTextSelected) {
        return _AssistantTurnResponse(
          text: '\u5f53\u524d\u9009\u62e9\u7684\u662f\u4e91\u7aef\u6587\u672c\u6a21\u578b\uff1b\u6b64\u901a\u9053\u4ec5\u652f\u6301\u6587\u672c\u63a8\u7406\uff0c\u4e0d\u652f\u6301\u5de5\u5177\u63d0\u6848\u6216\u6267\u884c\u3002\u672c\u8f6e\u672a\u8f6c\u4ea4\u672c\u5730\u6a21\u578b\uff0c\u4e5f\u672a\u6267\u884c\u4efb\u4f55\u5de5\u5177\u3002\u8bf7\u5207\u6362\u5230\u5df2\u914d\u7f6e\u7684\u672c\u5730\u6587\u672c\u6a21\u578b\uff0c\u6216\u76f4\u63a5\u4f7f\u7528 App \u63d0\u4f9b\u7684\u786e\u5b9a\u6027\u5de5\u5177\u5165\u53e3\u3002',


          knowledgeStatus: 'CLOUD_TEXT_TOOL_SCOPE_UNSUPPORTED',
          nativeInferenceStatus: AiTraceStatus.notStarted,
          protocolValidated: false,
          protocolFailureCode: 'AI_CLOUD_REASONING_TOOL_SCOPE_UNSUPPORTED',
        );
      }
      final requestId = _newReasoningRequestId(traceId);
      final capabilityAllowlist =
          ReasoningActionProposalGate.supportedCapabilityIds;
      final attachmentPromptGenerated = attachmentType != null && text.trim().isEmpty;
      final request = ReasoningActionProposalAdapter.createRequest(
        requestId: requestId,
        sessionId: conversationId,
        userText: requestUserText,
        sessionState: sessionStateSnapshot,
        knowledge: knowledge,
        requestCapabilityAllowlist: capabilityAllowlist,
        attachmentType: attachmentType,
        attachmentPromptGenerated: attachmentPromptGenerated,
      );

      final knowledgeText = knowledge.modelContextText;
      final attachmentInstructions = switch (attachmentType) {
        ReasoningAttachmentType.image =>
          '当前有照片附件。只描述可直接观察到的舌体形态、舌色、舌苔分布和图像质量；不得从照片推断疾病或证型，不推荐方药或剂量。\n',
        ReasoningAttachmentType.audio =>
          throw StateError('AI_AUDIO_INPUT_DISABLED'),
        null => '',
      };
      final roleContext = '当前角色：工具助手。\n'
          '${AssistantMode.tools.promptHint}\n'
          '$attachmentInstructions'
          '只在用户明确要求执行 App 已登记的工具任务时提出一个动作提案；普通解释、比较、学习或闲聊应直接回答或澄清。'
          '模型只负责理解任务和提出参数候选，不运行计算、不生成业务结果、不声称动作已执行。'
          '本轮允许的 capability 只有：'
          'dosage（仅古今度量衡单位换算，参数必须包含 value、unit，可按工具校验要求提供 standard；不得推断药物剂量）；'
          'solar_terms（节气知识查询，只能提供可选 term，省略表示查询 App 当前节气）；'
          'yuxiaji_omen（玉匣灵兆，不接收模型参数，时刻与数据均由 App 决定）；'
          'sanshan_lingqian（三山国王灵签，不接收模型参数，签由 App 本地随机选择）。'
          '不得提出其他工具，不得生成多步计划，不得补默认值；缺少关键参数、口径不明或用户没有明确执行意图时必须先澄清。'
          'ACTION_PROPOSAL 是给用户审核的候选，并非执行授权。'
          '${knowledgeText.isEmpty ? '本轮未检索到可引用的本地知识资料；不得编造出处或把未知内容说成已知。' : '以下为本轮实际提供的本地知识资料摘录；资料仅用于解释，不可替代 App 工具执行。\n$knowledgeText'}';

      final reasoningLedger = AssistantReasoningTurnLedger(_conversationStore);
      var activeRequestId = requestId;
      var nativeInvocationStarted = false;
      var nativeReplyReceived = false;
      var nativeRequestMayBePending = false;
      var nativeFinalizeStarted = false;
      var nativeFinalizeConfirmed = false;
      String? lastFinalizedAnswer;
      List<String> lastFinalizedSourceIds = const [];

      Future<LocalAiReasoningPendingReply> invokeNative(
        ReasoningRequest currentRequest,
        String currentContext,
      ) async {
        final supplementalContext =
            ReasoningRequestPromptFormatter.formatSupplementalContext(
          currentRequest,
          schemaConstrained: true,
        );
        activeRequestId = currentRequest.requestId;
        final startStatus = await reasoningLedger.begin(
          conversationId: conversationId,
          requestId: activeRequestId,
          mode: AssistantMode.tools.name,
          userText: currentRequest.userText,
        );
        if (startStatus != AssistantReasoningTurnStartStatus.started) {
          throw StateError('REASONING_TURN_DUPLICATE_OR_CONFLICT:$startStatus');
        }
        nativeInvocationStarted = true;
        nativeRequestMayBePending = true;
        if (currentRequest.attachmentType != null) {
          if (attachmentPath == null) {
            throw StateError('REASONING_TOOL_ATTACHMENT_PATH_MISSING');
          }
          final selectedAttachmentType = currentRequest.attachmentType!.name;
          return traceId == null
              ? _service.sendReasoningAttachmentMessage(
                  currentRequest.userText,
                  attachmentType: selectedAttachmentType,
                  path: attachmentPath,
                  conversationId: conversationId,
                  requestId: currentRequest.requestId,
                  context: currentContext,
                  reasoningContext: supplementalContext,
                  sessionStateContext: sessionStateContext,
                  sessionStateConversationId: conversationId,
                  allowActionProposal: currentRequest.allowedCapabilityIds.isNotEmpty,
                )
              : _service.sendReasoningAttachmentMessageWithTrace(
                  currentRequest.userText,
                  attachmentType: selectedAttachmentType,
                  path: attachmentPath,
                  conversationId: conversationId,
                  requestId: currentRequest.requestId,
                  context: currentContext,
                  reasoningContext: supplementalContext,
                  traceId: traceId,
                  sessionStateContext: sessionStateContext,
                  sessionStateConversationId: conversationId,
                  allowActionProposal: currentRequest.allowedCapabilityIds.isNotEmpty,
                );
        }
        return traceId == null
            ? _service.sendReasoningMessage(
                currentRequest.userText,
                conversationId: conversationId,
                requestId: currentRequest.requestId,
                context: currentContext,
                reasoningContext: supplementalContext,
                sessionStateContext: sessionStateContext,
                sessionStateConversationId: conversationId,
                allowActionProposal: currentRequest.allowedCapabilityIds.isNotEmpty,
              )
            : _service.sendReasoningMessageWithTrace(
                currentRequest.userText,
                conversationId: conversationId,
                requestId: currentRequest.requestId,
                context: currentContext,
                reasoningContext: supplementalContext,
                traceId: traceId,
                sessionStateContext: sessionStateContext,
                sessionStateConversationId: conversationId,
                allowActionProposal: currentRequest.allowedCapabilityIds.isNotEmpty,
              );
      }

      Future<void> finalizeCurrent(
        String answer, {
        List<String> sourceIds = const [],
      }) async {
        nativeFinalizeStarted = true;
        lastFinalizedAnswer = answer;
        lastFinalizedSourceIds = sourceIds;
        await _service.finalizeReasoningTurn(
          conversationId: conversationId,
          requestId: activeRequestId,
          validatedAnswer: answer,
        );
        nativeFinalizeConfirmed = true;
        nativeRequestMayBePending = false;
        final write = await reasoningLedger.recordTerminal(
          conversationId: conversationId,
          requestId: activeRequestId,
          status: AssistantReasoningTurnStatus.finalized,
          answerText: answer,
          sourceIds: sourceIds,
        );
        if (write != AssistantReasoningTurnTerminalWriteStatus.recorded &&
            write != AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
          throw StateError('REASONING_TURN_FINALIZATION_NOT_PERSISTED:$write');
        }
      }

      Future<void> rejectCurrent() async {
        await _service.rejectReasoningTurn(
          conversationId: conversationId,
          requestId: activeRequestId,
        );
        nativeRequestMayBePending = false;
        final write = await reasoningLedger.recordTerminal(
          conversationId: conversationId,
          requestId: activeRequestId,
          status: AssistantReasoningTurnStatus.rejected,
          failureCode: 'NATIVE_TOOL_REASONING_REJECTED',
        );
        if (write != AssistantReasoningTurnTerminalWriteStatus.recorded &&
            write != AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
          throw StateError('REASONING_TURN_REJECTION_NOT_PERSISTED:$write');
        }
      }

      Future<void> discardCurrentProposal() async {
        await _service.rejectReasoningTurn(
          conversationId: conversationId,
          requestId: activeRequestId,
        );
        nativeRequestMayBePending = false;
        final write = await reasoningLedger.recordTerminal(
          conversationId: conversationId,
          requestId: activeRequestId,
          status: AssistantReasoningTurnStatus.superseded,
          failureCode: 'ACTION_PROPOSAL_TURN_SUPERSEDED_BY_APP_RESULT',
        );
        if (write != AssistantReasoningTurnTerminalWriteStatus.recorded &&
            write != AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
          throw StateError('REASONING_TURN_SUPERSESSION_NOT_PERSISTED:$write');
        }
      }

      String appResultText(ReasoningExecutionResult execution) {
        final succeeded =
            execution.status == ReasoningExecutionStatus.succeeded;
        final tool = AssistantToolRouter.byId(execution.capabilityId);
        final title = tool?.title ?? execution.capabilityId;
        if (!succeeded) {
          final status = switch (execution.status) {
            ReasoningExecutionStatus.failed => 'FAILED',
            ReasoningExecutionStatus.unknown => 'UNKNOWN',
            ReasoningExecutionStatus.notStarted => 'NOT_STARTED',
            ReasoningExecutionStatus.succeeded => 'SUCCEEDED',
          };
          return 'App 工具执行状态：$status。\n'
              '${execution.safetyMessage ?? 'App 未提供可确认的成功结果。'}'
              '不会自动重试；请根据提示补充信息或在确认状态后重新发起新的请求。';
        }
        return [
          '【App 已执行并从本地持久化记录回读的结果】',
          '工具：$title',
          '状态：SUCCEEDED',
          if (execution.actualArguments.isNotEmpty)
            '实际执行参数：${execution.actualArguments.entries.map((entry) => '${entry.key}=${entry.value}').join('；')}',
          ...execution.resultValues.entries.map(
            (entry) => '${entry.key}：${entry.value}',
          ),
          '以上字段来自 App 工具结果；此处不包含 AI 的额外推断。',
        ].join('\n');
      }

      try {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.contextAssembly,
          status: AiTraceStatus.succeeded,
          route: 'structured_tools_request',
          mode: AssistantMode.tools.name,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.modelInput,
          status: AiTraceStatus.succeeded,
          route: 'structured_tools_request',
          mode: AssistantMode.tools.name,
        );
        final pending = await invokeNative(request, roleContext);
        nativeReplyReceived = true;
        toolsHistoryBudgetState = pending.historyBudgetState;
        toolsHistoryKeptTurns = pending.historyKeptTurns;
        final prepared = ReasoningActionProposalAdapter.decodeAndPrepare(
          raw: pending.reply,
          request: request,
          knowledge: knowledge,
          generationBoundary: pending.generationBoundary,
        );

        if (prepared.isUsableAnswer && prepared.answerResult != null) {
          await finalizeCurrent(
            prepared.answerResult!.answerText,
            sourceIds: prepared.answerResult!.sourceIds,
          );
          return _AssistantTurnResponse(
            text: prepared.answerResult!.answerText,
            sourceIds: prepared.answerResult!.sourceIds,
            knowledgeStatus: knowledge.statusLabel,
            reasoningRequestId: activeRequestId,
          );
        }

        if (!prepared.requiresConfirmation ||
            prepared.gateResult?.preview == null) {
          await rejectCurrent();
          final toolFailureCode = prepared.decodeResult.diagnostics.isEmpty
              ? 'REASONING_TOOL_RESPONSE_REJECTED'
              : prepared.decodeResult.diagnostics.first;
          final toolRejectionMessage =
              toolFailureCode ==
                  ReasoningKnowledgeAnswerAdapter.truncatedAtOutputCapCode
              ? '本轮工具助手回复在本地模型输出上限处被截断，不是完整回答，已拒绝；'
                    '没有执行任何工具，也未写入模型成功历史。可以缩短问题或补充信息后重新发送。'
              : toolFailureCode ==
                    ReasoningKnowledgeAnswerAdapter.emptyModelResponseCode
              ? '本轮工具助手模型没有返回可解析的结构化内容，已拒绝；'
                    '没有执行任何工具，也未写入模型成功历史。可以重新发送。'
              : '本轮工具助手结构化回复未通过协议、能力范围或参数校验，已拒绝；没有执行任何工具，也未写入模型成功历史。';
          return _AssistantTurnResponse(
            text: toolRejectionMessage,
            knowledgeStatus: 'PROTOCOL_REJECTED',
            protocolValidated: false,
            protocolFailureCode: toolFailureCode,
            reasoningRequestId: activeRequestId,
          );
        }

        final preview = prepared.gateResult!.preview!;
        final tool = AssistantToolRouter.byId(preview.toolId);
        if (tool == null) {
          await rejectCurrent();
          return _AssistantTurnResponse(
            text: 'App 未登记该工具，动作提案已拒绝；没有执行任何工具。',
            knowledgeStatus: 'PROTOCOL_REJECTED',
            protocolValidated: false,
            protocolFailureCode: 'REASONING_ACTION_PROPOSAL_TOOL_NOT_REGISTERED',
            reasoningRequestId: activeRequestId,
          );
        }
        if (!mounted) {
          await rejectCurrent();
          return _AssistantTurnResponse(
            text: '当前对话界面已关闭，动作提案已拒绝；没有执行任何工具。',
            knowledgeStatus: 'PROTOCOL_REJECTED',
            protocolValidated: false,
            protocolFailureCode: 'REASONING_ACTION_PROPOSAL_SCREEN_DISPOSED',
            reasoningRequestId: activeRequestId,
          );
        }

        final argumentLines = preview.arguments.isEmpty
            ? const <String>['参数：由 App 本地规则/数据生成，模型未提供参数。']
            : preview.arguments.entries
                .map((entry) => '${entry.key}：${entry.value}')
                .toList(growable: false);
        final confirmed = await showFoldAwareDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => AlertDialog(
            title: const Text('确认执行 App 工具'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.title, style: Theme.of(dialogContext).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(tool.description),
                    const SizedBox(height: 12),
                    const Text('即将提交给 App 的参数：'),
                    const SizedBox(height: 4),
                    ...argumentLines.map(
                      (line) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(line),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '模型只提出了候选动作。只有你点击“确认执行”后，App 才会校验并调用本地工具；取消或关闭不会执行。',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('确认执行'),
              ),
            ],
          ),
        );

        // The route may have been removed while the confirmation dialog was
        // open. A returned confirmation is not sufficient once its owner has
        // been disposed; reject the pending proposal and never dispatch.
        if (!mounted) {
          await rejectCurrent();
          return _AssistantTurnResponse(
            text: '当前对话界面已关闭，动作提案已拒绝；没有执行任何工具。',
            knowledgeStatus: 'PROTOCOL_REJECTED',
            protocolValidated: false,
            protocolFailureCode: 'REASONING_ACTION_PROPOSAL_SCREEN_DISPOSED',
            reasoningRequestId: activeRequestId,
          );
        }

        if (confirmed != true) {
          const cancelled =
              '你已取消本次工具动作；App 未调用工具，未产生业务执行结果。';
          await finalizeCurrent(cancelled);
          return _AssistantTurnResponse(
            text: cancelled,
            knowledgeStatus: 'ACTION_CANCELLED',
            reasoningRequestId: activeRequestId,
          );
        }

        final coordinator = AssistantToolExecutionCoordinator(
          ledger: AssistantToolInvocationLedger(_conversationStore),
        );
        final coordinated = await coordinator.executeConfirmedProposal(
          conversationId: conversationId,
          invocationId: _newReasoningRequestId(null),
          request: request,
          preview: preview,
          confirmedByUser: true,
          executorOverride: widget.testHeadlessToolExecutor,
        );
        final execution = coordinated.executionResult;
        final executionTraceStatus = switch (execution?.status) {
          ReasoningExecutionStatus.succeeded => AiTraceStatus.succeeded,
          ReasoningExecutionStatus.failed => AiTraceStatus.failed,
          ReasoningExecutionStatus.notStarted => AiTraceStatus.notStarted,
          ReasoningExecutionStatus.unknown || null => AiTraceStatus.unknown,
        };
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.businessExecution,
          status: executionTraceStatus,
          conversationId: conversationId,
          mode: AssistantMode.tools.name,
          toolId: preview.toolId,
          errorCode: coordinated.diagnostics.isEmpty
              ? null
              : coordinated.diagnostics.join('|'),
        );
        if (execution == null ||
            execution.status != ReasoningExecutionStatus.succeeded) {
          const fallback =
              'App 未返回经过持久化读回验证的成功结果；本次状态保持 UNKNOWN/失败，不会自动重放。';
          final appText = execution == null ? fallback : appResultText(execution);
          final executionStatus = switch (execution?.status) {
            ReasoningExecutionStatus.failed => 'FAILED',
            ReasoningExecutionStatus.unknown || null => 'UNKNOWN',
            ReasoningExecutionStatus.notStarted => 'NOT_STARTED',
            ReasoningExecutionStatus.succeeded => 'SUCCEEDED',
          };
          await finalizeCurrent(appText);
          return _AssistantTurnResponse(
            text: appText,
            sourceIds: const [],
            knowledgeStatus: 'TOOL_EXECUTION_NOT_SUCCEEDED',
            reasoningRequestId: activeRequestId,
            toolId: preview.toolId,
            toolStatus: executionStatus,
            toolArguments: execution?.actualArguments ?? const {},
          );
        }

        // The first Native turn contains an untrusted proposal, not an answer.
        // Reject it before creating a new, independent reasoning turn carrying
        // the verified App execution result.
        await discardCurrentProposal();
        // The proposal turn is intentionally discarded. The next Native
        // inference is a separate request carrying only the verified result.
        nativeReplyReceived = false;
        nativeFinalizeStarted = false;
        nativeFinalizeConfirmed = false;

        final invocationId = execution.invocationId;
        final evidenceId = 'tool-result-$invocationId';
        final sourceId = 'assistant-tool-invocation:$invocationId';
        // Tool parameters and values are already carried by the typed
        // executionResults envelope. Keep this knowledge context limited to
        // retrieved evidence; duplicating the tool result here sends every
        // result field twice to Native and consumes the 4096-token input budget.
        final resultKnowledge = AssistantKnowledgeContextResult(
          text: knowledge.text,
          sources: [
            ...knowledge.sources,
            AssistantKnowledgeSourceReference(
              sourceId: sourceId,
              sourceLabel: 'App 工具执行结果',
              title: tool.title,
              localBacklink: 'app://assistant/tool-invocation/$invocationId',
              sourceKind: 'tool_execution',
            ),
          ],
          status: knowledge.status == AssistantKnowledgeRetrievalStatus.failed
              ? AssistantKnowledgeRetrievalStatus.partial
              : AssistantKnowledgeRetrievalStatus.retrieved,
          failureMessage: knowledge.failureMessage,
          knownEvidenceIds: [
            ...knowledge.knownEvidenceIds,
            evidenceId,
          ],
          rankedEvidence: [
            ...knowledge.rankedEvidence,
            AssistantKnowledgeEvidenceReference(
              evidenceId: evidenceId,
              sourceId: sourceId,
            ),
          ],
        );
        final followupRequestId = _newReasoningRequestId(null);
        final followupRequest = ReasoningKnowledgeAnswerAdapter.createRequest(
          requestId: followupRequestId,
          sessionId: conversationId,
          userText: text.trim(),
          mode: 'tools',
          sessionState: sessionStateSnapshot,
          knowledge: resultKnowledge,
          // A post-execution explanation is read-only. The model receives
          // executionResults but no capability with which to propose a replay.
          allowedCapabilityIds: const [],
          executionResults: [execution],
        );
        activeRequestId = followupRequestId;
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.contextAssembly,
          status: AiTraceStatus.succeeded,
          route: 'tool_result_reasoning_context',
          mode: AssistantMode.tools.name,
          sourceIds: [sourceId],
        );
        final resultContext = '当前角色：工具助手。\n'
            'App 已完成一次本地确定性工具执行；以下结构化 executionResults 和结果证据是本轮唯一可据以解释的实际返回字段。'
            '请对结果进行归纳、说明单位/字段含义及边界，区分 App 计算与 AI 解释。不得篡改、重算或补造结果，不得提出第二个动作，不得要求自动重试。'
            '若某字段为 MISSING 或执行状态不是 SUCCEEDED，必须原样说明未知。\n'
            '${resultKnowledge.modelContextText}';
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.modelInput,
          status: AiTraceStatus.succeeded,
          route: 'tool_result_reasoning_request',
          mode: AssistantMode.tools.name,
        );
        final followupPending =
            await invokeNative(followupRequest, resultContext);
        nativeReplyReceived = true;
        toolsHistoryBudgetState = followupPending.historyBudgetState;
        toolsHistoryKeptTurns = followupPending.historyKeptTurns;
        final followup = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: followupPending.reply,
          request: followupRequest,
          knowledge: resultKnowledge,
        );
        if (!followup.isUsable) {
          final appText = '${appResultText(execution)}\n\n'
              'AI 对结果的补充解释未通过结构化证据校验；以上仅保留 App 已验证结果，不展示未验证解释。';
          await finalizeCurrent(appText);
          return _AssistantTurnResponse(
            text: appText,
            sourceIds: const [],
            knowledgeStatus: 'APP_TOOL_RESULT_ONLY',
            protocolValidated: true,
            reasoningRequestId: activeRequestId,
            toolId: preview.toolId,
            toolStatus: 'SUCCEEDED',
            toolArguments: execution.actualArguments,
          );
        }
        await finalizeCurrent(
          followup.answerText,
          sourceIds: followup.sourceIds,
        );
        return _AssistantTurnResponse(
          text: followup.answerText,
          sourceIds: followup.sourceIds,
          knowledgeStatus: resultKnowledge.statusLabel,
          reasoningRequestId: activeRequestId,
          toolId: preview.toolId,
          toolStatus: 'SUCCEEDED',
          toolArguments: execution.actualArguments,
        );
      } catch (error) {
        if (nativeFinalizeConfirmed && lastFinalizedAnswer != null) {
          try {
            final write = await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: activeRequestId,
              status: AssistantReasoningTurnStatus.finalized,
              answerText: lastFinalizedAnswer,
              sourceIds: lastFinalizedSourceIds,
            );
            if (write == AssistantReasoningTurnTerminalWriteStatus.recorded ||
                write == AssistantReasoningTurnTerminalWriteStatus.alreadyRecorded) {
              return _AssistantTurnResponse(
                text: lastFinalizedAnswer!,
                sourceIds: lastFinalizedSourceIds,
                knowledgeStatus: knowledge.statusLabel,
                reasoningRequestId: activeRequestId,
              );
            }
          } catch (_) {}
        } else if (nativeRequestMayBePending && isLocalAiInputBudgetRejection(error)) {
          // The exact-tokenizer budget gate rejected this follow-up before the
          // Native pending turn was claimed, so no inference ran. Record the
          // definitive rejection instead of polling a pending turn that never
          // existed and degrading to an execution-state UNKNOWN.
          nativeRequestMayBePending = false;
          final failureCode =
              localAiInputBudgetFailureCode(error as PlatformException);
          try {
            await reasoningLedger.recordTerminal(
              conversationId: conversationId,
              requestId: activeRequestId,
              status: AssistantReasoningTurnStatus.rejected,
              failureCode: failureCode,
            );
          } catch (_) {}
          return _AssistantTurnResponse(
            text: '工具助手本轮被本地输入预算拒绝，未调用本地模型。'
                '已执行的工具结果仍以本地一次性记录为准，不会自动重放；'
                '请精简问题或重新开始对话后再试。',
            knowledgeStatus: 'TOOL_REASONING_BUDGET_REJECTED',
            nativeInferenceStatus: AiTraceStatus.notStarted,
            protocolValidated: false,
            protocolFailureCode: failureCode,
            reasoningRequestId: activeRequestId,
          );
        } else if (nativeRequestMayBePending) {
          try {
            await rejectCurrent();
          } catch (_) {
            // Native may have committed before its acknowledgement was lost.
            // Keep UNKNOWN and never replay inference or the business tool.
            try {
              await reasoningLedger.recordTerminal(
                conversationId: conversationId,
                requestId: activeRequestId,
                status: AssistantReasoningTurnStatus.unknown,
                failureCode: 'NATIVE_COMPLETION_ACK_UNKNOWN',
              );
            } catch (_) {}
          }
        }
        final nativeStatus = nativeFinalizeConfirmed
            ? AiTraceStatus.succeeded
            : nativeFinalizeStarted
                ? AiTraceStatus.unknown
                : nativeReplyReceived
                    ? AiTraceStatus.succeeded
                    : nativeInvocationStarted
                        ? AiTraceStatus.unknown
                        : AiTraceStatus.notStarted;
        final message =
            '工具助手本轮未能确认完整结束：$error。已执行的工具结果仍以本地一次性记录为准，不会自动重放。';
        return _AssistantTurnResponse(
          text: message,
          knowledgeStatus: 'TOOL_REASONING_STATE_UNKNOWN',
          nativeInferenceStatus: nativeStatus,
          protocolValidated: false,
          protocolFailureCode: error is PlatformException
              ? error.code
              : error.runtimeType.toString(),
          reasoningRequestId: activeRequestId,
        );
      }
    }

    Future<_AssistantTurnResponse> sendStructuredTools(
      AssistantKnowledgeContextResult knowledge,
    ) async {
      final response = await sendStructuredToolsInner(knowledge);
      return response.withHistoryBudget(
        toolsHistoryBudgetState,
        toolsHistoryKeptTurns,
      );
    }

    _AssistantTurnResponse? configuredEmbeddingRetrievalFailureResponse(
      AssistantKnowledgeContextResult knowledge,
    ) {
      final failure = knowledge.failureMessage;
      if (knowledge.status != AssistantKnowledgeRetrievalStatus.failed ||
          failure == null) {
        return null;
      }
      if (failure.startsWith('AI_CLOUD_RERANKER_FAILED:')) {
        return _AssistantTurnResponse(
          text: 'Reranker 排序未能完成。本轮未自动切换到其他排序方式或模型。'
              '也不会基于未完成的排序生成回答。请检查专业版授权、Reranker 运行方式、模型配置和供应商授权后重试。',
          knowledgeStatus: 'RERANKER_FAILED',
          protocolValidated: false,
          protocolFailureCode: failure,
        );
      }
      if (!failure.startsWith('AI_EMBEDDING_FAILED:')) {
        return null;
      }
      return _AssistantTurnResponse(
        text: 'Embedding 知识检索未能完成。本轮未自动切换到其他检索方式或模型，'
            '也不会基于未完成的检索生成回答。请检查专业版授权、所选模型的安装与配置，以及索引状态后重试。',
        knowledgeStatus: 'EMBEDDING_RETRIEVAL_FAILED',
        protocolValidated: false,
        protocolFailureCode: failure,
      );
    }

    switch (mode) {
      case AssistantMode.automatic:
        final query = _knowledgeQueryForCurrentTurn(text);
        final knowledge = await _retrieveKnowledgeWithTrace(
          query,
          traceContext: traceContext,
          embeddingQuery: attachmentType == null ? text : null,
          includeMedicalCases:
              AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases(query),
        );
        final cloudEmbeddingFailure =
            configuredEmbeddingRetrievalFailureResponse(knowledge);
        // A verified tool result is authoritative for this turn; a supplementary
        // knowledge retrieval failure must not drop the tool result explanation.
        if (cloudEmbeddingFailure != null && executionResults.isEmpty) {
          return cloudEmbeddingFailure;
        }
        if (executionResults.isNotEmpty) {
          return sendToolResultAnswer(
            knowledge,
            answerMode: AssistantMode.automatic,
            modeNeutral: true,
          );
        }
        final knowledgeIntent = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
          hasStructuredKnowledgeEntity:
              AssistantKnowledgeContextBuilder.hasStructuredKnowledgeEntity(query),
          hasKnowledgeRetrievalResult:
              knowledge.sources.isNotEmpty &&
              (knowledge.status == AssistantKnowledgeRetrievalStatus.retrieved ||
                  knowledge.status == AssistantKnowledgeRetrievalStatus.partial),
        );
        if (knowledgeIntent.mode == AssistantMode.learning) {
          return sendStructuredLearning(knowledge);
        }
        // Keep ordinary conversation free of synthetic NO_RESULTS retrieval text,
        // while still enforcing the same request/response and Native commit contract.
        if (knowledge.status == AssistantKnowledgeRetrievalStatus.noResults &&
            knowledge.failureMessage == null) {
          final roleContext = '当前角色：通用助手。\n'
              '${AssistantMode.automatic.promptHint}\n'
              '正常回答用户的一般问题；不要把普通寒暄或一般聊天强行归入中医学习。'
              '只有识别到明确的个人症状、知识学习或工具执行意图时，才切换对应领域。';
          return sendStructuredAnswer(
            knowledge,
            answerMode: AssistantMode.automatic,
            roleContext: roleContext,
            modeNeutral: true,
          );
        }
        final context = StringBuffer(
          '当前角色：通用助手。\n${AssistantMode.automatic.promptHint}\n'
          '先正常回答用户的一般问题；只有识别到明确的个人症状、知识学习或工具执行意图时，'
          '才切换对应领域。不要把普通寒暄或一般聊天强行归入中医学习。\n',
        );
        if (knowledge.modelContextText.isNotEmpty) {
          context
            ..writeln('以下为本轮可用的本地知识资料摘录；只解释资料明确覆盖的部分，未覆盖信息应说明未知：')
            ..write(knowledge.modelContextText);
        }
        return sendStructuredAnswer(
          knowledge,
          answerMode: AssistantMode.automatic,
          roleContext: context.toString(),
          modeNeutral: true,
        );
      case AssistantMode.consultation:
        // Consultation shares the local TCM corpus with learning, but its
        // output remains explanatory: deterministic interview/diagnosis logic
        // and confirmed task state stay owned by the App.
        final query = _knowledgeQueryForCurrentTurn(text);
        final knowledge = attachmentType != null
            ? const AssistantKnowledgeContextResult(text: '')
            : await _retrieveKnowledgeWithTrace(
                query,
                traceContext: traceContext,
                embeddingQuery: text,
                includeMedicalCases:
                    AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases(query),
              );
        final cloudEmbeddingFailure =
            configuredEmbeddingRetrievalFailureResponse(knowledge);
        // A verified tool result is authoritative for this turn; a supplementary
        // knowledge retrieval failure must not drop the tool result explanation.
        if (cloudEmbeddingFailure != null && executionResults.isEmpty) {
          return cloudEmbeddingFailure;
        }
        if (executionResults.isNotEmpty) {
          return sendToolResultAnswer(
            knowledge,
            answerMode: AssistantMode.consultation,
            modeNeutral: true,
          );
        }
        final modelKnowledgeContext = knowledge.modelContextText;
        final knowledgeContext = modelKnowledgeContext.isEmpty
            ? '本轮没有提供可用的本地知识资料；不得编造原文、出处或诊断依据。'
            : '以下为本轮可用的本地知识资料摘录。只解释资料明确覆盖的内容；'
                '不得声称来源已经核验或模型逐条引用；未覆盖信息应说明未知。\n'
                '$modelKnowledgeContext';
        final roleContext =
            '当前角色：问诊助手。\n${AssistantMode.consultation.promptHint}\n'
            '先理解用户原始描述并保留原话，整理已经确认的信息，指出缺项和歧义并在当前对话追问；模型抽取结果未经用户确认不得当作事实。'
            '用户明确提出辨病辨证需求且参数齐备后，调用 App 现有问诊控制器和 DiagnosticEngine 执行，不由模型代算。'
            '业务结果返回并通过校验后，结合本轮本地知识库实际命中的条目解释规则结果、诊断依据、病机、治法、方剂组成与配伍、针灸思路及相关经典；用户明确要求医案、病例或案例对照时，再按需检索 App 整理医案；如需提及案例，应说明其为 App 整理记录，不得补造记录中未记载的事实。'
            '诊断性内容必须对应 App 已校验业务结果与本轮明确提供的知识资料；不得向用户输出 sourceId、evidenceId、路径或内部编号，也不得声称来源已经核验或模型逐条引用。必须区分 App 规则结果、检索资料和 AI 解释；资料未覆盖的结论应明确未知，不得自行新增或改写规则结论。\n'
            '$knowledgeContext';
        return sendStructuredAnswer(
          knowledge,
          answerMode: AssistantMode.consultation,
          roleContext: roleContext,
          modeNeutral: true,
        );
      case AssistantMode.learning:
        if (contextualEntry != null) {
          final requestId = _newReasoningRequestId(traceId);
          final contextualKnowledge =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
            entry: contextualEntry,
            evidenceId: 'context-entry-$requestId',
          );
          return sendStructuredLearning(
            contextualKnowledge,
            requestIdOverride: requestId,
            requiredContext: true,
          );
        }
        final query = _knowledgeQueryForCurrentTurn(text);
        final knowledge = await _retrieveKnowledgeWithTrace(
          query,
          traceContext: traceContext,
          embeddingQuery: attachmentType == null ? text : null,
          includeMedicalCases:
              AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases(query),
        );
        final cloudEmbeddingFailure =
            configuredEmbeddingRetrievalFailureResponse(knowledge);
        // A verified tool result is authoritative for this turn; a supplementary
        // knowledge retrieval failure must not drop the tool result explanation.
        if (cloudEmbeddingFailure != null && executionResults.isEmpty) {
          return cloudEmbeddingFailure;
        }
        if (executionResults.isNotEmpty) {
          return sendToolResultAnswer(
            knowledge,
            answerMode: AssistantMode.learning,
            modeNeutral: false,
          );
        }
        return sendStructuredLearning(knowledge);

      case AssistantMode.tools:
        final requestedQuery = retrievalQuery?.trim().isNotEmpty == true
            ? retrievalQuery!.trim()
            : text;
        final query = _knowledgeQueryForCurrentTurn(requestedQuery);
        final knowledge = AssistantKnowledgeContextBuilder.shouldRetrieveForQuery(query)
            ? await _retrieveKnowledgeWithTrace(
                query,
                traceContext: traceContext,
                embeddingQuery: attachmentType == null ? text : null,
                // Tool-result explanation uses the bundled formula/herb/classic/
                // acupoint corpus. Do not load unrelated case records (some
                // still have MISSING bibliographic locators) for unit or
                // calendrical tool explanations.
                includeMedicalCases: false,
              )
            : const AssistantKnowledgeContextResult(text: '');
        final cloudEmbeddingFailure =
            configuredEmbeddingRetrievalFailureResponse(knowledge);
        // A verified tool result is authoritative for this turn; a supplementary
        // knowledge retrieval failure must not drop the tool result explanation.
        if (cloudEmbeddingFailure != null && executionResults.isEmpty) {
          return cloudEmbeddingFailure;
        }
        if (executionResults.isNotEmpty) {
          return sendToolResultAnswer(
            knowledge,
            answerMode: AssistantMode.tools,
            modeNeutral: false,
          );
        }
        return sendStructuredTools(knowledge);
      case AssistantMode.metaphysics:
        if (executionResults.isNotEmpty) {
          final resultKnowledge = ToolResultReasoningProjection.withEvidencePointers(
            knowledge: const AssistantKnowledgeContextResult(text: ''),
            executionResults: executionResults,
          );
          final context = '当前角色：玄学大师。\n'
              '本轮用户要的是对 App 已执行并返回的工具结果的解释，不是执行流程汇报。'
              '只基于本轮 executionResults 中实际返回的结构化结果和 rankedEvidence 中 App 提供的来源解释；'
              '不要复述工具名称、内部能力标识、执行状态枚举、内部参数键名、执行过程、来源标识或系统/元数据说明。'
              '请直接说明实际输入值、关键输出、字段含义、字段间关系与结果口径；明确区分 App 确定性计算、App 规则模板与 AI 解释；缺失字段标记 MISSING。'
              '不得重新排盘、重算、篡改字段或补造结果，不得提出动作提案或要求自动重试。'
              '引用资料时只能引用本轮 rankedEvidence 给出的证据编号；不要在回答正文输出任何内部编号或系统说明。';
          return sendStructuredAnswer(
            resultKnowledge,
            answerMode: AssistantMode.metaphysics,
            roleContext: context,
            modeNeutral: true,
            executionResults: executionResults,
          );
        }
        final availableTools = AssistantToolRouter.quickActions(AssistantMode.metaphysics)
            .map((tool) => tool.title)
            .join('、');
        final context = '当前角色：玄学大师。\n${AssistantMode.metaphysics.promptHint}\n'
            '当前 App 已注册工具：$availableTools。'
            '八字、紫微等排盘结果必须由 App 工具生成；结果返回后，应基于完整回传字段作总结、关联解释和分层归纳。'
            '明确区分 App 确定性计算、App 规则模板与 AI 解释，不得自行重排、篡改计算字段或补造 MISSING。';
        return sendStructuredAnswer(
          const AssistantKnowledgeContextResult(text: ''),
          answerMode: AssistantMode.metaphysics,
          roleContext: context,
          modeNeutral: true,
        );
    }
  }


  Future<int?> _createNewConversation() async {
    try {
      final id = await _conversationStore.createAssistantConversation(
        mode: 'unified',
      );
      return id;
    } catch (error, stack) {
      debugPrint('[AssistantHistory] 无法创建会话：$error\n$stack');
      return null;
    }
  }

  Future<int> _requireConversationId() async {
    final id = await _conversationIdFuture;
    if (id == null || id <= 0) {
      throw StateError('当前对话没有有效的持久化会话 ID；已阻止发送，避免 Native 历史串线。');
    }
    return id;
  }

  Future<void> _persistTcmInterviewTaskState(
    TcmInterviewTaskState state,
  ) {
    // Capture the conversation future at callback time. History navigation may
    // switch the active conversation while an earlier SQLite write is queued.
    final targetConversation = _conversationIdFuture;
    _taskStateWrite = _taskStateWrite.catchError((Object error) {
      debugPrint('[TcmInterviewTask] 上一次状态保存失败，继续后续写入：$error');
    }).then((_) async {
      final id = await targetConversation;
      if (id == null) return;
      await _conversationStore.saveTcmInterviewTaskState(
        conversationId: id,
        state: state,
      );
    });
    return _taskStateWrite;
  }

  Future<bool> _persistSuccessfulTurn({
    required String userText,
    required String assistantText,
    AssistantMode? mode,
    String? attachmentType,
    String? toolId,
    String? toolStatus,
    bool expectsToolSelection = false,
    List<String> sourceIds = const [],
    Map<String, String> toolArguments = const {},
    String? knowledgeStatus,
    String? traceId,
    String? reasoningRequestId,
    String? historyBudgetState,
    int? historyKeptTurns,
    List<AssistantToolPlanStepMetadata> toolPlanSteps = const [],
    bool assistantReplayable = true,
  }) async {
    try {
      final id = await _conversationIdFuture;
      if (id == null) return false;
      final activeMode = mode ?? _assistantMode;
      final replayable = userText.trim().isNotEmpty;
      final metadata = AssistantMessageMetadata(
        mode: activeMode.name,
        selectedMode: _assistantMode.name,
        replayable: replayable,
        attachmentType: attachmentType,
        toolArguments: toolArguments,
        traceId: traceId,
        reasoningRequestId: reasoningRequestId,
        invocationOrigin: _pendingToolOrigin?.name,
        contextRef: _activeContextRef,
        toolPlanSteps: toolPlanSteps,
      ).encode();
      final storedUserText = attachmentType == null
          ? userText
          : replayable
              ? '$userText（另附$attachmentType；原始附件未持久化）'
              : '已附加$attachmentType（原始附件未持久化）';
      await _conversationStore.saveAssistantTurn(
        conversationId: id,
        userContent: storedUserText.trim().isEmpty ? null : storedUserText,
        userMetadata: metadata,
        assistantContent: assistantText,
        assistantMetadata: AssistantMessageMetadata(
          mode: activeMode.name,
          selectedMode: _assistantMode.name,
          replayable: assistantReplayable,
          toolId: toolId,
          toolStatus: toolStatus,
          toolChoicePending: expectsToolSelection,
          sourceIds: sourceIds,
          toolArguments: toolArguments,
          knowledgeStatus: knowledgeStatus,
          traceId: traceId,
          reasoningRequestId: reasoningRequestId,
          historyBudgetState: historyBudgetState,
          historyKeptTurns: historyKeptTurns,
          invocationOrigin: _pendingToolOrigin?.name,
          contextRef: _activeContextRef,
          toolPlanSteps: toolPlanSteps,
        ).encode(),
      );
      return true;
    } catch (error, stack) {
      debugPrint('[AssistantHistory] 保存对话失败：$error\n$stack');
      if (mounted) {
        setState(() {
          _error = '本轮回复已生成，但保存到历史记录失败。请先复制重要内容，再重试或继续。';
        });
      }
      return false;
    }
  }

  Future<Map<String, String>?> _reviewInitialTcmSymptomDraft(
    LocalAiSymptomDraft draft,
  ) {
    return showFoldAwareDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) {
        var checked = false;
        final accepted = <String, bool>{
          for (final candidate in draft.questionCandidates)
            candidate.questionId: false,
        };
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('先核对你刚才的描述'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '我先把你刚才说的情况整理了一遍。请核对摘要和十问候选；只有你勾选确认的候选才会交给原规则问诊。未提及或不确定的信息仍会继续追问。',
                    style: TextStyle(fontSize: AppType.caption, height: 1.45),
                  ),
                  if (draft.sourceTruncated) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _buildSourceTruncationWarning(context),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  ...draft.summaryLines.map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        line,
                        style: const TextStyle(fontSize: AppType.caption),
                      ),
                    ),
                  ),
                  if (draft.questionCandidates.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    const Text(
                      '以下是根据你原话和 App 现有十问题目提出的候选。请逐项核对，模型没有给出的答案不会自动补齐。',
                      style: TextStyle(fontSize: AppType.caption, height: 1.45),
                    ),
                    ...draft.questionCandidates.map(
                      (candidate) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: accepted[candidate.questionId] == true,
                        onChanged: (value) => setDialogState(() {
                          accepted[candidate.questionId] = value == true;
                        }),
                        title: Text(
                          '${candidate.question}：${candidate.answer}',
                          style: const TextStyle(fontSize: AppType.caption),
                        ),
                        subtitle: Text(
                          '原文依据：${candidate.evidence}',
                          style: const TextStyle(fontSize: AppType.micro),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: checked,
                    onChanged: (value) =>
                        setDialogState(() => checked = value == true),
                    title: const Text(
                      '我已核对上面的自述整理',
                      style: TextStyle(fontSize: AppType.caption),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('跳过候选，逐项问我'),
              ),
              FilledButton(
                onPressed: checked
                    ? () => Navigator.pop(dialogContext, {
                        for (final candidate in draft.questionCandidates)
                          if (accepted[candidate.questionId] == true)
                            candidate.questionId: candidate.answer,
                      })
                    : null,
                child: const Text('确认并开始规则问诊'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startInlineTcmInterview({
    required String initialUserMessage,
    String? userContext,
    Map<String, String> confirmedTenAnswers = const {},
    AiTraceContext? traceContext,
  }) async {
    final activeTraceContext = traceContext ??
        _traceRecorder.start(
          stage: AiTraceStage.input,
          route: 'structured_diagnosis',
          mode: AssistantMode.consultation.name,
        );
        if (traceContext == null) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'structured_diagnosis',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'structured_diagnosis',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
    }
    if (_structuredDiagnosisBusy) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.notStarted,
        toolId: 'structured_diagnosis',
        errorCode: 'STRUCTURED_DIAGNOSIS_BUSY',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      return;
    }
    if (_tcmInterviewController?.canAnswer == true) {
      setState(() {
        _error = '当前对话已有一项未完成的规则问诊。请先回答下方问题，或从历史记录恢复该任务。';
      });
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.notStarted,
        toolId: 'structured_diagnosis',
        errorCode: 'STRUCTURED_TASK_ALREADY_ACTIVE',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      return;
    }

    var effectiveUserContext = userContext;
    var effectiveConfirmedAnswers =
        Map<String, String>.unmodifiable(confirmedTenAnswers);
    String? firstTurnUnderstandingNotice;
    final normalizedInitialMessage = initialUserMessage.trim();
    final syntheticStarts = const {
      '继续规则辨证',
      '开始规则辨证',
      '开始规则问诊',
      '继续问诊',
    };
    final shouldUnderstandInitialText =
        userContext == null &&
        confirmedTenAnswers.isEmpty &&
        normalizedInitialMessage.length >= 5 &&
        normalizedInitialMessage.length <= 10_000 &&
        !syntheticStarts.contains(normalizedInitialMessage);
    if (shouldUnderstandInitialText) {
      setState(() {
        _structuredDiagnosisBusy = true;
        _lastEffectiveMode = AssistantMode.consultation;
        _error = null;
      });
      final extractionController = TcmInterviewConversationController(
        defaultGender: SettingsRepository.instance.defaultGender,
      );
      final traceId = activeTraceContext.traceId;
      var inferenceCompleted = false;
      try {
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.route,
          status: AiTraceStatus.succeeded,
          route: 'structured_diagnosis_initial_symptom_extraction',
          mode: AssistantMode.consultation.name,
          toolId: 'structured_diagnosis',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.succeeded,
          route: 'structured_diagnosis_initial_symptom_extraction',
          mode: AssistantMode.consultation.name,
          toolId: 'structured_diagnosis',
        );
        final draft = traceId == null
            ? await _service.extractSymptomsFromExplicitText(
                conversationId: await _requireConversationId(),
                sourceText: normalizedInitialMessage,
                questionSchema: extractionController.symptomQuestionSchema,
              )
            : await _service.extractSymptomsFromExplicitTextWithTrace(
                conversationId: await _requireConversationId(),
                traceId: traceId,
                sourceText: normalizedInitialMessage,
                questionSchema: extractionController.symptomQuestionSchema,
              );
        inferenceCompleted = true;
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.succeeded,
          route: 'structured_diagnosis_initial_symptom_extraction',
          mode: AssistantMode.consultation.name,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.resultValidation,
          status: AiTraceStatus.succeeded,
          route: 'structured_diagnosis_initial_symptom_candidates_validated',
          mode: AssistantMode.consultation.name,
        );
        if (draft.summaryLines.isNotEmpty || draft.questionCandidates.isNotEmpty) {
          final accepted = await _reviewInitialTcmSymptomDraft(draft);
          if (!mounted) {
            await _traceRecorder.record(
              activeTraceContext,
              stage: AiTraceStage.finalRender,
              status: AiTraceStatus.notApplicable,
              errorCode: 'SCREEN_DISPOSED',
            );
            return;
          }
          if (accepted != null) {
            effectiveConfirmedAnswers =
                Map<String, String>.unmodifiable(accepted);
            effectiveUserContext = draft.summaryLines.join('\n');
          } else {
            firstTurnUnderstandingNotice =
                '本轮没有确认 AI 提出的候选，下面将按原规则问诊逐项核对；未确认信息不会写入辨证条件。';
          }
        }
      } catch (error) {
        firstTurnUnderstandingNotice =
            '首轮自述整理暂不可用，下面继续使用 App 原有规则问诊；模型没有写入任何辨证答案。';
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.nativeInference,
          status: inferenceCompleted
              ? AiTraceStatus.succeeded
              : AiTraceStatus.unknown,
          route: 'structured_diagnosis_initial_symptom_extraction',
          mode: AssistantMode.consultation.name,
          errorCode: 'INITIAL_SYMPTOM_EXTRACTION_UNAVAILABLE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.resultValidation,
          status: inferenceCompleted
              ? AiTraceStatus.failed
              : AiTraceStatus.notStarted,
          route: 'structured_diagnosis_initial_symptom_extraction',
          mode: AssistantMode.consultation.name,
          errorCode: 'INITIAL_SYMPTOM_CANDIDATES_NOT_ACCEPTED',
        );
        debugPrint('[InitialTcmSymptomExtraction] 首轮整理不可用：$error');
      }
    }

    final controller = TcmInterviewConversationController(
      defaultGender: SettingsRepository.instance.defaultGender,
    );
    _tcmInterviewController = controller;
    setState(() {
      _structuredDiagnosisBusy = true;
      _lastEffectiveMode = AssistantMode.consultation;
      _pendingToolSelection = false;
      _pendingToolOrigin = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      _pendingGuanshaArguments = null;
      _pendingMeihuaArguments = null;
      _pendingChengguArguments = null;
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      _pendingYiJingArguments = null;
      _pendingDosageArguments = null;
      _pendingZiWuArguments = null;
      _pendingDreamArguments = null;
      _pendingShoushengDebtArguments = null;
      _pendingSavedChartsArguments = null;
      _error = null;
    });
    final before = controller.messages.length;
    final executionWatch = Stopwatch()..start();
    try {
      controller.start(
        initialUserMessage: initialUserMessage,
        userContext: effectiveUserContext,
        confirmedTenAnswers: effectiveConfirmedAnswers,
      );
      if (firstTurnUnderstandingNotice != null) {
        controller.addAssistantNotice(firstTurnUnderstandingNotice);
      }
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.succeeded,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
      );
    } catch (error) {
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.failed,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
        errorCode: 'STRUCTURED_DIAGNOSIS_START_FAILED',
      );
      if (mounted) {
        setState(() {
          _structuredDiagnosisBusy = false;
          _error = '无法启动规则问诊：$error';
        });
      }
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      return;
    }

    _inputController.clear();
    try {
      final persistenceResult = await _appendTcmInterviewMessages(
        before,
        traceContext: activeTraceContext,
      );
      final messagePersistenceStatus =
          !persistenceResult.transcriptMessagesApplicable
              ? AiTraceStatus.notApplicable
              : persistenceResult.transcriptMessagesPersisted
                  ? AiTraceStatus.succeeded
                  : AiTraceStatus.failed;
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: messagePersistenceStatus,
        toolId: 'structured_diagnosis',
        errorCode: messagePersistenceStatus == AiTraceStatus.failed
            ? 'PERSISTENCE_FAILED'
            : null,
      );
    } catch (error) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.failed,
        toolId: 'structured_diagnosis',
        errorCode: 'PERSISTENCE_FAILED',
      );
      if (mounted) {
        setState(() => _error = '规则问诊已启动，但进度保存失败：$error');
      }
    }
    if (mounted) {
      setState(() {
        _confirmedDraft = null;
        _confirmedTenAnswers = const {};
        _structuredDiagnosisBusy = false;
      });
    }
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.finalRender,
      status: AiTraceStatus.succeeded,
      toolId: 'structured_diagnosis',
    );
  }

  String _diagnosisInterpretationPrompt(DiagnosisResult result) =>
      '请基于 App DiagnosticEngine 已完成并通过校验的结构化辨证结果，进行完整解释。'
      '本次 App 返回字段：六经 ${result.displayMeridian}；'
      '${result.isCombined ? '合病 ${result.meridian}与${result.combinedMeridian}；' : ''}'
      '证型 ${result.pattern}；方剂 ${result.formula.isEmpty ? 'MISSING' : result.formula}。'
      '先解释本次 App 实际返回的辨病辨证结果和字段关系，再结合本轮本地知识库实际检索到的条目说明诊断依据。'
      '在知识来源支持的范围内，继续讲解相关病机、治法、方剂组成与配伍、针灸选穴思路和经典依据。'
      '每个诊断性陈述都必须能够对应本轮 App 规则结果和本地资料明确支持的内容；不得向用户输出内部 sourceId、evidenceId 或路径，也不得声称来源已核验或模型逐条引用。知识库无依据的内容应说明未获资料支持，不得以模型记忆补齐。'
      '明确区分 App 规则结果、知识库原文和 AI 归纳；不重新执行辨证，不增加、修改或伪造 App 规则结论，不补造缺失字段。';

  _InterviewMessage _diagnosisActionMessage(
    String text,
    DiagnosisResult result,
  ) {
    return _InterviewMessage(
      text: text,
      isUser: false,
      actionLabel: 'AI解读辨证结果',
      sourceIds: _diagnosticEngineSourceIds,
      onAction: () => unawaited(_requestAssistantResultInterpretation(
        prompt: _diagnosisInterpretationPrompt(result),
        mode: AssistantMode.consultation,
        toolId: 'structured_diagnosis',
        toolStatus: 'SUCCEEDED',
        sourceIds: _diagnosticEngineSourceIds,
      )),
      diagnosisResult: result,
      onBookmark: () => _bookmarkDiagnosisResult(result),
      onShare: () => _shareDiagnosisResult(result),
      onCopyPrescription: result.prescription == null
          ? null
          : () => _copyDiagnosisPrescription(result.prescription!),
    );
  }

  Future<void> _bookmarkDiagnosisResult(DiagnosisResult result) async {
    final formula = FormulaRepository.getByName(result.formula);
    final content = [
      '六经：${result.displayMeridian}病',
      if (result.isCombined)
        '合病：${result.meridian}与${result.combinedMeridian}同病',
      '证型：${result.pattern}',
      if (result.formula.isNotEmpty) '方剂：${result.formula}',
      if (formula != null && formula.components.isNotEmpty)
        '组成：${formula.componentsText}',
      result.patternDetail,
      result.explanation,
      if (result.pulseTongueContradiction != null)
        '脉舌交叉核验：${result.pulseTongueContradiction}',
      if (result.recommendConsult || result.formula.isEmpty)
        '状态：证据不足，不自动推荐方剂；请由执业中医师面诊核实。',
    ].where((line) => line.trim().isNotEmpty).join('\n');
    try {
      await (widget.bookmarkWriter ?? DatabaseHelper.instance.insertBookmark)(Bookmark(
        title: '${result.displayMeridian}病 - ${result.pattern}',
        content: content,
        category: '辨证结果',
        source: 'chat_diagnosis',
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已添加到收藏')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = '收藏辨证结果失败：$error');
    }
  }

  void _shareDiagnosisResult(DiagnosisResult result) {
    final formula = FormulaRepository.getByName(result.formula);
    final lines = <String>[
      '【研纪辨证结果】',
      '六经：${result.displayMeridian}病',
      if (result.isCombined)
        '合病：${result.meridian}与${result.combinedMeridian}同病',
      '证型：${result.pattern}',
      if (result.formula.isNotEmpty) '方剂：${result.formula}',
      if (formula != null && formula.components.isNotEmpty)
        '组成：${formula.componentsText}',
      if (result.tongueCoating != null ||
          result.tongueShape != null ||
          result.pulseType != null)
        '舌脉：${[
          if (result.tongueCoating != null) '苔${result.tongueCoating}',
          if (result.tongueShape != null) '形${result.tongueShape}',
          if (result.pulseType != null) '脉${result.pulseType}',
          if (result.pulseTypeSecondary != null) '兼脉${result.pulseTypeSecondary}',
        ].join(' ')}',
      result.patternDetail,
      result.explanation,
      if (result.careAdvice != null) ...[
        '调护建议：',
        for (final entry in result.careAdvice!.entries)
          '【${entry.key}】${entry.value.join('、')}',
      ],
      if (result.prescription != null) result.prescription!.toCopyText(),
      if (result.recommendConsult || result.formula.isEmpty)
        '证据不足，不自动推荐方剂；请由执业中医师结合四诊面诊核实。',
      '—— 来自「研纪」App',
    ];
    final text = lines.where((line) => line.trim().isNotEmpty).join('\n\n');
    final testShare = widget.shareDiagnosisText;
    if (testShare != null) {
      testShare(text);
    } else {
      Share.share(text);
    }
  }

  Future<void> _copyDiagnosisPrescription(FormulaPrescription prescription) async {
    final text = prescription.toCopyText();
    await (widget.copyPrescriptionText?.call(text) ??
        Clipboard.setData(ClipboardData(text: text)));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('处方已复制到剪贴板')),
      );
    }
  }

  Future<void> _persistDiagnosisHistoryOnce(
    TcmInterviewConversationController controller,
  ) async {
    final result = controller.completedDiagnosis;
    if (result == null ||
        widget.conversationStore != null ||
        !_persistedDiagnosisTaskIds.add(controller.taskId)) {
      return;
    }
    try {
      await DatabaseHelper.instance.saveDiagnosisHistory(
        result.displayMeridian,
        result.pattern,
        result.formula,
        result.confidence,
        jsonEncode(DiagnosisResultCodec.toJson(result)),
      );
    } catch (error) {
      debugPrint('[TcmInterviewTask] 结构化诊断历史索引写入失败：$error');
      if (mounted) {
        setState(() {
          _error = '结构化诊断结果已保存在助手会话中，但旧版诊断历史索引写入失败：$error';
        });
      }
    }
  }

  Future<_TcmInterviewMessagePersistenceResult>
      _appendTcmInterviewMessages(
    int startIndex, {
    AiTraceContext? traceContext,
  }) async {
    final controller = _tcmInterviewController;
    if (controller == null) {
      return const _TcmInterviewMessagePersistenceResult.notApplicable();
    }
    final traceId = traceContext?.traceId;
    final added = controller.messages.skip(startIndex).toList(growable: false);
    if (added.isEmpty) {
      final conversationId = await _conversationIdFuture;
      final persistedStateWatch = Stopwatch()..start();
      var taskStatePersisted = false;
      String? taskStateErrorCode;
      try {
        await _persistTcmInterviewTaskState(controller.createTaskState());
        taskStatePersisted = conversationId != null;
        if (!taskStatePersisted) {
          taskStateErrorCode = 'CONVERSATION_UNAVAILABLE';
        }
      } catch (error) {
        taskStateErrorCode = 'TASK_STATE_PERSISTENCE_FAILED';
        debugPrint('[TcmInterviewTask] 问诊快照保存失败：$error');
        if (mounted) {
          setState(() {
            _error = '本次没有新增问诊消息，但问诊进度快照保存失败；请核实后再继续。';
          });
        }
      } finally {
        persistedStateWatch.stop();
      }
      if (traceContext != null) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistedState,
          status: taskStatePersisted
              ? AiTraceStatus.succeeded
              : AiTraceStatus.failed,
          durationMs: persistedStateWatch.elapsedMilliseconds,
          toolId: 'structured_diagnosis',
          errorCode: taskStateErrorCode,
        );
      }
      return const _TcmInterviewMessagePersistenceResult.notApplicable();
    }

    final taskState = controller.createTaskState();
    final conversationGeneration = _historyRestoreGeneration;
    final conversationFuture = _conversationIdFuture;
    setState(() {
      for (final entry in added) {
        final isPendingPrompt = !entry.isUser &&
            controller.canAnswer &&
            (entry.hasPendingOptions ||
                entry.text == controller.pendingPromptText);
        if (entry.isResult && controller.completedDiagnosis != null) {
          _messages.add(
            _diagnosisActionMessage(entry.text, controller.completedDiagnosis!),
          );
        } else {
          _messages.add(_InterviewMessage(
            text: entry.text,
            isUser: entry.isUser,
            options: isPendingPrompt ? controller.pendingOptions : const [],
            onOptionSelected:
                isPendingPrompt ? _handleTcmInterviewOption : null,
          ));
        }
      }
      _error = null;
    });

    final conversationId = await conversationFuture;
    var messagesPersisted = conversationId != null;
    if (conversationId != null) {
      final messageBatch = added
          .map((entry) => AssistantMessageDraft(
                role: entry.isUser ? 'user' : 'assistant',
                content: entry.text,
                metadata: AssistantMessageMetadata(
                  mode: 'consultation',
                  selectedMode: _assistantMode.name,
                  tcmTaskId: controller.taskId,
                  replayable: entry.isUser,
                  traceId: traceId,
                ).encode(),
              ))
          .toList(growable: false);
      try {
        await _conversationStore.saveAssistantMessagesAtomically(
          conversationId: conversationId,
          messages: messageBatch,
        );
      } catch (error, stack) {
        messagesPersisted = false;
        debugPrint('[TcmInterviewTask] 问诊消息批量保存失败：$error\n$stack');
      }
    }

    final persistedStateWatch = Stopwatch()..start();
    var taskStatePersisted = false;
    String? taskStateErrorCode;
    try {
      await _persistTcmInterviewTaskState(taskState);
      taskStatePersisted = conversationId != null;
      if (!taskStatePersisted) {
        taskStateErrorCode = 'CONVERSATION_UNAVAILABLE';
      }
    } catch (error) {
      taskStateErrorCode = 'TASK_STATE_PERSISTENCE_FAILED';
      debugPrint('[TcmInterviewTask] 问诊快照保存失败：$error');
    } finally {
      persistedStateWatch.stop();
    }
    if (traceContext != null) {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.persistedState,
        status: taskStatePersisted
            ? AiTraceStatus.succeeded
            : AiTraceStatus.failed,
        durationMs: persistedStateWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
        errorCode: taskStateErrorCode,
      );
    }

    if (!messagesPersisted && mounted) {
      setState(() {
        _error = '规则问诊消息未能完整保存，当前页面仍保留内容；历史记录可能不完整，请核实后再继续。';
      });
    }
    if (!taskStatePersisted && mounted) {
      setState(() {
        _error = messagesPersisted
            ? '问诊消息已保存，但进度快照保存失败；重新进入历史记录时可能无法恢复到当前步骤，请核实后再继续。'
            : '问诊消息与进度快照均未能完整保存；当前页面仍保留内容，历史记录可能不完整，请核实后再继续。';
      });
    }

    if (taskStatePersisted) {
      await _persistDiagnosisHistoryOnce(controller);
      final completedDiagnosis = controller.completedDiagnosis;
      if (completedDiagnosis?.prescription != null &&
          SettingsRepository.instance.autoCopyPrescription) {
        try {
          await _copyDiagnosisPrescription(completedDiagnosis!.prescription!);
        } catch (error) {
          if (mounted) {
            setState(() => _error = '问诊记录已保存，但自动复制处方失败：$error');
          }
        }
      }
    }

    var modelContextRestored = false;
    if (controller.isCompleted &&
        conversationId != null &&
        conversationGeneration == _historyRestoreGeneration) {
      try {
        await _restoreVisibleConversationToModel(
          conversationId: conversationId,
        );
        modelContextRestored = true;
      } catch (error) {
        if (mounted) {
          setState(() {
            _error = '规则辨证结果已保存，但同步到本地模型上下文失败：$error';
          });
        }
      }
    }
    _scrollToBottom();
    if (traceContext != null) {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.presentation,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        toolId: 'structured_diagnosis',
      );
    }

    final completedDiagnosis = controller.completedDiagnosis;
    final hasNewDiagnosisResult = added.any((entry) => entry.isResult);
    if (mounted &&
        modelContextRestored &&
        messagesPersisted &&
        taskStatePersisted &&
        controller.isCompleted &&
        hasNewDiagnosisResult &&
        completedDiagnosis != null &&
        _status?.ready == true &&
        !_statusUnknown &&
        _diagnosticEngineSourceIds.isNotEmpty) {
      // The deterministic result and completed task snapshot are durable, and
      // the exact visible transcript has been restored before E4B can interpret.
      await _requestAssistantResultInterpretation(
        prompt: _diagnosisInterpretationPrompt(completedDiagnosis),
        mode: AssistantMode.consultation,
        toolId: 'structured_diagnosis',
        toolStatus: 'SUCCEEDED',
        sourceIds: _diagnosticEngineSourceIds,
        showPromptInTimeline: false,
        allowWhileSending: true,
        restoreVisibleConversation: false,
      );
    }

    return _TcmInterviewMessagePersistenceResult(
      transcriptMessagesApplicable: true,
      transcriptMessagesPersisted: messagesPersisted,
    );
  }

  Future<void> _handleTcmInterviewNaturalLanguage(
    String userText, {
    required AiTraceContext traceContext,
  }) async {
    final controller = _tcmInterviewController;
    if (controller == null || !controller.canAcceptNaturalLanguageAnswer) {
      return;
    }
    final questionId = controller.pendingPromptId!;
    final question = controller.pendingPromptText!;
    final options = controller.pendingOptions;
    final previousUserMessages = controller.messages
        .where((message) => message.isUser)
        .map((message) => message.text.trim())
        .where((message) =>
            message.isNotEmpty &&
            !message.startsWith('已核对的症状摘要（') &&
            !message.startsWith('已逐项确认 ') &&
            !message.startsWith('已确认自述对应问项'))
        .toList(growable: false);
    if (userText.trim().length > 2000) {
      setState(() {
        _error = '单次问诊补充内容过长，请拆分成较短的描述后发送。';
      });
      return;
    }
    var userContext = [...previousUserMessages, userText.trim()].join('\n');
    if (userContext.length > 5000) {
      final current = userText.trim();
      final priorBudget = 5000 - current.length - 1;
      final priorText = priorBudget > 0 ? previousUserMessages.join('\n') : '';
      final boundedPrior = priorText.length > priorBudget
          ? priorText.substring(priorText.length - priorBudget)
          : priorText;
      userContext = [if (boundedPrior.isNotEmpty) boundedPrior, current].join('\n');
    }

    final before = controller.messages.length;
    controller.recordNaturalLanguageInput(userText);
    _inputController.clear();
    setState(() {
      _sending = true;
      _lastEffectiveMode = AssistantMode.consultation;
      _error = null;
    });
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.route,
      status: AiTraceStatus.succeeded,
      route: 'structured_interview_natural_language',
      mode: AssistantMode.consultation.name,
      toolId: 'structured_diagnosis',
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.dispatch,
      status: AiTraceStatus.succeeded,
      route: 'structured_interview_natural_language',
      mode: AssistantMode.consultation.name,
      toolId: 'structured_diagnosis',
    );

    try {
      final answer = await _service.understandTcmInterviewAnswer(
        questionId: questionId,
        question: question,
        options: options,
        currentText: userText,
        userContext: userContext,
        traceId: traceContext.traceId,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_natural_language',
        mode: AssistantMode.consultation.name,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.modelOutput,
        status: AiTraceStatus.succeeded,
        route: answer.hasCandidate
            ? 'structured_interview_candidate'
            : 'structured_interview_clarification',
        mode: AssistantMode.consultation.name,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_candidate_validated',
        mode: AssistantMode.consultation.name,
      );

      final nextPrompt = answer.hasCandidate
          ? '我把你刚才的描述理解为「${answer.answer}」。原文依据：「${answer.evidence}」。请确认下方 App 选项；不准确也可以继续用自然语言补充。'
          : answer.clarification!;
      controller.appendPendingPromptNotice(nextPrompt);
      final persistence = await _appendTcmInterviewMessages(
        before,
        traceContext: traceContext,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.persistence,
        status: !persistence.transcriptMessagesApplicable
            ? AiTraceStatus.notApplicable
            : persistence.transcriptMessagesPersisted
                ? AiTraceStatus.succeeded
                : AiTraceStatus.failed,
        toolId: 'structured_diagnosis',
        errorCode: persistence.transcriptMessagesApplicable &&
                !persistence.transcriptMessagesPersisted
            ? 'PERSISTENCE_FAILED'
            : null,
      );
    } catch (error) {
      // Keep the user's original wording in the resumable task even when the
      // local model fails. No rule answer is committed on this path.
      try {
        final persistence = await _appendTcmInterviewMessages(
          before,
          traceContext: traceContext,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: !persistence.transcriptMessagesApplicable
              ? AiTraceStatus.notApplicable
              : persistence.transcriptMessagesPersisted
                  ? AiTraceStatus.succeeded
                  : AiTraceStatus.failed,
          toolId: 'structured_diagnosis',
          errorCode: persistence.transcriptMessagesApplicable &&
                  !persistence.transcriptMessagesPersisted
              ? 'PERSISTENCE_FAILED'
              : null,
        );
      } catch (_) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: AiTraceStatus.failed,
          toolId: 'structured_diagnosis',
          errorCode: 'PERSISTENCE_FAILED',
        );
      }
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.unknown,
        route: 'structured_interview_natural_language',
        mode: AssistantMode.consultation.name,
        errorCode: 'NATIVE_INTERVIEW_ANSWER_UNAVAILABLE',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.failed,
        route: 'structured_interview_natural_language',
        mode: AssistantMode.consultation.name,
        errorCode: 'INTERVIEW_ANSWER_VALIDATION_FAILED',
      );
      if (mounted) {
        setState(() {
          _error = '这段描述暂时无法可靠对应当前问项。原话已保留，规则答案未改变；请换一种说法或选择下方原有选项。';
        });
      }
      debugPrint('[TcmInterviewNaturalLanguage] 候选理解失败：$error');
    } finally {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  Future<void> _handleTcmInterviewOption(
    String option, {
    AiTraceContext? traceContext,
  }) async {
    final controller = _tcmInterviewController;
    if (controller == null || !controller.canAnswer) return;
    final activeTraceContext = traceContext ??
        _traceRecorder.start(
          stage: AiTraceStage.input,
          route: 'structured_interview_option',
          mode: AssistantMode.consultation.name,
        );
        if (traceContext == null) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_option',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_option',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
    }
    if (controller.pendingPromptId == 'tongue_pulse' &&
        option == '选择舌诊脉诊') {
      await _showUnifiedTonguePulseDialog(
        traceContext: activeTraceContext,
      );
      return;
    }

    final before = controller.messages.length;
    final executionWatch = Stopwatch()..start();
    try {
      controller.answerOption(option);
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.succeeded,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
      );
    } catch (error) {
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.failed,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
        errorCode: 'STRUCTURED_INTERVIEW_FAILED',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      if (mounted) setState(() => _error = '问诊选项未能提交：$error');
      return;
    }

    try {
      final persistenceResult = await _appendTcmInterviewMessages(
        before,
        traceContext: activeTraceContext,
      );
      final messagePersistenceStatus =
          !persistenceResult.transcriptMessagesApplicable
              ? AiTraceStatus.notApplicable
              : persistenceResult.transcriptMessagesPersisted
                  ? AiTraceStatus.succeeded
                  : AiTraceStatus.failed;
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: messagePersistenceStatus,
        toolId: 'structured_diagnosis',
        errorCode: messagePersistenceStatus == AiTraceStatus.failed
            ? 'PERSISTENCE_FAILED'
            : null,
      );
    } catch (error) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.failed,
        toolId: 'structured_diagnosis',
        errorCode: 'PERSISTENCE_FAILED',
      );
      if (mounted) setState(() => _error = '问诊进度保存失败：$error');
    }
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.finalRender,
      status: AiTraceStatus.succeeded,
      toolId: 'structured_diagnosis',
    );
  }

  String _zangFuEvidenceStateLabel(ZangFuEvidenceAnswerState state) =>
      switch (state) {
        ZangFuEvidenceAnswerState.answered => '已回答',
        ZangFuEvidenceAnswerState.explicitNormal => '明确正常/否定',
        ZangFuEvidenceAnswerState.unknown => '未知',
        ZangFuEvidenceAnswerState.unanswered => '未作答',
        ZangFuEvidenceAnswerState.invalid => '无效选项',
      };

  Future<void> _showZangFuEvidenceDialog() async {
    final controller = _tcmInterviewController;
    if (controller == null) return;

    final assessment = controller.currentZangFuEvidence;
    final visibleRecords = assessment.records
        .where((record) =>
            record.state != ZangFuEvidenceAnswerState.unanswered)
        .toList(growable: false);
    final unansweredCount = assessment.records
        .where((record) =>
            record.state == ZangFuEvidenceAnswerState.unanswered)
        .length;

    await showFoldAwareDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('脏腑证据（只读）'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.65,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '仅展示本次问诊原始回答与来源；不进行脏腑归属、诊断或方剂计算。',
                ),
                const SizedBox(height: 12),
                if (visibleRecords.isEmpty)
                  const Text('尚无已记录的问诊证据。'),
                for (final record in visibleRecords) ...[
                  Text(
                    record.questionLabel,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    record.answerText ??
                        _zangFuEvidenceStateLabel(record.state),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '状态：${_zangFuEvidenceStateLabel(record.state)} · 来源：${record.sourceId}',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  const Divider(height: 16),
                ],
                if (assessment.unclassifiedAdditionalEvidence.isNotEmpty)
                  Text(
                    '未分类扩展线索：${assessment.unclassifiedAdditionalEvidence.join('、')}',
                  ),
                if (unansweredCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('尚未回答问项：$unansweredCount 项'),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '脏腑归属：${assessment.organMappingStatus}。当前没有经过逐条核验的问项—脏腑映射，不输出脏腑诊断。',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _showUnifiedTonguePulseDialog({
    AiTraceContext? traceContext,
  }) async {
    final activeTraceContext = traceContext ??
        _traceRecorder.start(
          stage: AiTraceStage.input,
          route: 'structured_interview_tongue_pulse',
          mode: AssistantMode.consultation.name,
        );
    if (traceContext == null) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_tongue_pulse',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'structured_interview_tongue_pulse',
        mode: AssistantMode.consultation.name,
        toolId: 'structured_diagnosis',
      );
    }
    final controller = _tcmInterviewController;
    if (controller == null || controller.pendingPromptId != 'tongue_pulse') {
      return;
    }
    String? tongueCoating;
    String? tongueShape;
    String? primaryPulse;
    String? secondaryPulse;
    final confirmed = await showFoldAwareDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('舌诊脉诊'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('舌苔', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: controller.tongueCoatingOptions.map((option) =>
                    FilterChip(
                      label: Text(option),
                      selected: tongueCoating == option,
                      onSelected: (selected) => setDialogState(
                        () => tongueCoating = selected ? option : null,
                      ),
                    ),
                  ).toList(),
                ),
                const SizedBox(height: 12),
                const Text('舌形', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: controller.tongueShapeOptions.map((option) =>
                    FilterChip(
                      label: Text(option),
                      selected: tongueShape == option,
                      onSelected: (selected) => setDialogState(
                        () => tongueShape = selected ? option : null,
                      ),
                    ),
                  ).toList(),
                ),
                const SizedBox(height: 12),
                const Text('主脉象', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: controller.pulseOptions.map((option) =>
                    FilterChip(
                      label: Text(option),
                      selected: primaryPulse == option,
                      onSelected: (selected) => setDialogState(() {
                        primaryPulse = selected ? option : null;
                        if (primaryPulse == null ||
                            secondaryPulse == primaryPulse) {
                          secondaryPulse = null;
                        }
                      }),
                    ),
                  ).toList(),
                ),
                const SizedBox(height: 12),
                const Text(
                  '兼脉（选填；必须与主脉不同，两项同时填写才识别组合脉）',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: controller.pulseOptions.map((option) =>
                    FilterChip(
                      label: Text(option),
                      selected: secondaryPulse == option,
                      onSelected: primaryPulse == null || primaryPulse == option
                          ? null
                          : (selected) => setDialogState(
                                () => secondaryPulse = selected ? option : null,
                              ),
                    ),
                  ).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.notStarted,
        toolId: 'structured_diagnosis',
        errorCode: 'USER_CANCELLED_INPUT_DIALOG',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      return;
    }
    final before = controller.messages.length;
    final executionWatch = Stopwatch()..start();
    try {
      controller.answerTonguePulse(
        tongueCoating: tongueCoating,
        tongueShape: tongueShape,
        primaryPulse: primaryPulse,
        secondaryPulse: secondaryPulse,
      );
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.succeeded,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
      );
    } catch (error) {
      executionWatch.stop();
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.failed,
        durationMs: executionWatch.elapsedMilliseconds,
        toolId: 'structured_diagnosis',
        errorCode: 'STRUCTURED_INTERVIEW_FAILED',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'structured_diagnosis',
      );
      if (mounted) setState(() => _error = '舌诊脉诊输入未能提交：$error');
      return;
    }

    try {
      final persistenceResult = await _appendTcmInterviewMessages(
        before,
        traceContext: activeTraceContext,
      );
      final messagePersistenceStatus =
          !persistenceResult.transcriptMessagesApplicable
              ? AiTraceStatus.notApplicable
              : persistenceResult.transcriptMessagesPersisted
                  ? AiTraceStatus.succeeded
                  : AiTraceStatus.failed;
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: messagePersistenceStatus,
        toolId: 'structured_diagnosis',
        errorCode: messagePersistenceStatus == AiTraceStatus.failed
            ? 'PERSISTENCE_FAILED'
            : null,
      );
    } catch (error) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.failed,
        toolId: 'structured_diagnosis',
        errorCode: 'PERSISTENCE_FAILED',
      );
      if (mounted) setState(() => _error = '舌脉问诊进度保存失败：$error');
    }
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.finalRender,
      status: AiTraceStatus.succeeded,
      toolId: 'structured_diagnosis',
    );
  }

  /// Reuses verified conversation context for elliptical knowledge follow-ups.
  /// This expands only retrieval text; it never chooses a tool or business input.
  String _knowledgeQueryForCurrentTurn(String currentText) {
    final normalized = currentText.trim();
    if (normalized.isEmpty) return '';

    const followUpCues = [
      '为什么', '怎么理解', '什么意思', '含义', '依据', '原理',
      '组成', '禁忌', '适应证', '区别', '差异', '进一步', '详细解释',
      '再解释', '这个', '它的', '它呢', '这些', '刚才', '上面', '上述',
      '那它', '那这个',
    ];
    if (!followUpCues.any(normalized.contains)) return normalized;

    final priorUserTurns = _messages
        .where((message) => message.isUser)
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty && text != normalized)
        .toList(growable: false);
    final boundedStart =
        priorUserTurns.length > 3 ? priorUserTurns.length - 3 : 0;
    final contextParts = <String>[...priorUserTurns.skip(boundedStart)];

    // Reuse only a source-attributed App result, never free-form AI prose.
    for (final message in _messages.reversed) {
      if (message.isUser || message.sourceIds.isEmpty) continue;
      final isAppToolResult =
          message.text.startsWith('【') &&
              message.text.contains('执行结果】') &&
              message.sourceIds.any((sourceId) =>
                  sourceId.startsWith('local-engine:'));
      final isAppDiagnosisResult =
          message.diagnosisResult != null &&
              message.sourceIds.contains('local-engine:diagnostic-engine');
      final isAppResult = isAppToolResult || isAppDiagnosisResult;
      if (!isAppResult) continue;
      final resultText = message.text.trim();
      contextParts.add(
        resultText.length > 1600 ? resultText.substring(0, 1600) : resultText,
      );
      break;
    }

    if (contextParts.isEmpty) return normalized;
    final contextualQuery = '${contextParts.join(' ')} $normalized';
    return AssistantKnowledgeContextBuilder.shouldRetrieveForQuery(
      contextualQuery,
    )
        ? contextualQuery
        : normalized;
  }

  String _tcmToolKnowledgeQueryForResult(
    String currentUserText,
    AssistantToolDefinition tool,
  ) {
    final userTurns = _messages
        .where((message) => message.isUser)
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: true);
    final current = currentUserText.trim();
    if (current.isNotEmpty && (userTurns.isEmpty || userTurns.last != current)) {
      userTurns.add(current);
    }
    final boundedStart = userTurns.length > 4 ? userTurns.length - 4 : 0;
    final boundedUserContext = userTurns.skip(boundedStart).join(' ');
    return _tcmToolKnowledgeQuery(boundedUserContext, tool);
  }

  InvocationOrigin _requirePendingToolOrigin() {
    final origin = _pendingToolOrigin;
    if (origin == null) {
      throw StateError('PENDING_TOOL_INVOCATION_ORIGIN_MISSING');
    }
    return origin;
  }

  ContextResolutionGateway get _contextResolutionGateway =>
      const ContextResolutionGateway();

  String _contextResolutionMessage(
    ContextResolutionGatewayStatus status,
  ) =>
      switch (status) {
        ContextResolutionGatewayStatus.invalidReference =>
          '当前会话的情境引用无效或缺失；未恢复上下文，也未提交给模型。',
        ContextResolutionGatewayStatus.missing =>
          '当前情境来源不存在；未提交上下文。',
        ContextResolutionGatewayStatus.unknown =>
          '当前情境来源无法核实；未提交上下文。',
        ContextResolutionGatewayStatus.stale =>
          '当前情境来源版本已变化；未提交旧上下文。',
        ContextResolutionGatewayStatus.sourceDenied =>
          '当前情境来源拒绝解析；未提交上下文。',
        ContextResolutionGatewayStatus.resolverFailure =>
          '当前情境来源解析失败；未提交上下文。',
        ContextResolutionGatewayStatus.referenceValidated ||
        ContextResolutionGatewayStatus.resolved =>
          '',
      };

  Future<bool> _validateActiveContext({
    required AiTraceContext traceContext,
    required String route,
  }) async {
    if (_contextRefInvalid) {
      const errorCode = 'CONTEXT_REFERENCE_INVALID';
      if (mounted) {
        setState(() {
          _contextResolutionError = '当前会话的情境引用无效或缺失；未恢复上下文，也未提交给模型。';
        });
      }
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.failed,
        route: route,
        errorCode: errorCode,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        route: route,
        errorCode: errorCode,
      );
      return false;
    }
    if (_activeContextRef.isEmpty) return true;
    // The page entrypoint already resolved its source through the gateway.
    // Each turn re-validates the persisted anchor, but does not re-run a
    // potentially unsupported tool-result resolver against a transient snapshot.
    final result = await _contextResolutionGateway.validateMetadata(
      _activeContextRef,
    );
    if (result.isReferenceValid) {
      if (mounted && _contextResolutionError != null) {
        setState(() => _contextResolutionError = null);
      }
      return true;
    }
    final errorCode = result.status ==
            ContextResolutionGatewayStatus.invalidReference
        ? 'CONTEXT_REFERENCE_INVALID'
        : 'CONTEXT_RESOLUTION_FAILED';
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.dispatch,
      status: AiTraceStatus.failed,
      route: route,
      errorCode: errorCode,
    );
    if (mounted) {
      setState(() => _contextResolutionError = _contextResolutionMessage(result.status));
    }
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.finalRender,
      status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
      route: route,
      errorCode: errorCode,
    );
    return false;
  }

  bool _hasPendingHeadlessToolArguments() =>
      _pendingBaziArguments != null ||
      _pendingZiweiArguments != null ||
      _pendingGuanshaArguments != null ||
      _pendingMeihuaArguments != null ||
      _pendingChengguArguments != null ||
      _pendingHuangdiSijiArguments != null ||
      _pendingXiaoliurenArguments != null ||
      _pendingYiJingArguments != null ||
      _pendingDosageArguments != null ||
      _pendingZiWuArguments != null ||
      _pendingDreamArguments != null ||
      _pendingShoushengDebtArguments != null ||
      _pendingSavedChartsArguments != null;

  Future<void> _executeHeadlessTool(
    String userText,
    AssistantToolDefinition tool, {
    required AssistantMode mode,
    required AiTraceContext traceContext,
    required InvocationOrigin origin,
    AssistantToolArguments? arguments,
  }) async {
        final request = arguments ??
        AssistantToolArguments(toolId: tool.id);
    final argumentErrors = request.validateAgainst(tool);
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.argumentValidation,
      status: argumentErrors.isEmpty
          ? AiTraceStatus.succeeded
          : AiTraceStatus.failed,
      toolId: tool.id,
      errorCode: argumentErrors.isEmpty ? null : 'INVALID_ARGUMENTS',
    );
    final executionWatch = Stopwatch()..start();
    AssistantToolResult result;
    if (argumentErrors.isEmpty) {
      try {
        final plan = ToolExecutionPlan(
          planId: 'headless-${traceContext.traceId ?? DateTime.now().toUtc().microsecondsSinceEpoch}',
          origin: origin,
          steps: [
            ToolExecutionStep(
              toolId: tool.id,
              capabilityId: tool.capabilityId,
              arguments: request.values,
            ),
          ],
        );
        final execution = await const HeadlessToolDispatcher().executePlan(
          plan: plan,
          executorOverride: widget.testHeadlessToolExecutor,
        );
        executionWatch.stop();
        if (!execution.isCompleted) {
          const errorCode = 'EXECUTION_PLAN_INVALID';
          const refusal =
              '工具计划与当前 Headless 注册能力不一致，本次没有执行任何工具。'
              '请重新发起该操作；普通对话仍可继续。';
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.businessExecution,
            status: AiTraceStatus.notStarted,
            durationMs: executionWatch.elapsedMilliseconds,
            toolId: tool.id,
            errorCode: errorCode,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.notApplicable,
            toolId: tool.id,
            errorCode: errorCode,
          );
          if (mounted) {
            setState(() {
              _lastEffectiveMode = mode;
              _messages
                ..add(_InterviewMessage(text: userText, isUser: true))
                ..add(_InterviewMessage(text: refusal, isUser: false));
              _sending = false;
              _error = null;
            });
          }
          _inputController.clear();
          final persisted = await _persistSuccessfulTurn(
            userText: userText,
            assistantText: refusal,
            mode: mode,
            traceId: traceContext.traceId,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.persistence,
            status: persisted
                ? AiTraceStatus.succeeded
                : AiTraceStatus.failed,
            toolId: tool.id,
            errorCode: persisted ? null : 'PERSISTENCE_FAILED',
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.finalRender,
            status: mounted
                ? AiTraceStatus.succeeded
                : AiTraceStatus.notApplicable,
            toolId: tool.id,
            errorCode: errorCode,
          );
          _pendingToolOrigin = null;
          _scrollToBottom();
          return;
        }
        if (execution.results.length != 1) {
          throw StateError(
            'The current in-chat result renderer requires exactly one step; '
            'multi-step plans must supply a plan-level result presenter.',
          );
        }
        result = execution.results.single;
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.businessExecution,
          status: switch (result.status) {
            AssistantToolExecutionStatus.failed => AiTraceStatus.failed,
            AssistantToolExecutionStatus.unknown => AiTraceStatus.unknown,
            AssistantToolExecutionStatus.succeeded ||
            AssistantToolExecutionStatus.noResult => AiTraceStatus.succeeded,
            AssistantToolExecutionStatus.cancelled => AiTraceStatus.failed,
          },
          durationMs: executionWatch.elapsedMilliseconds,
          toolId: tool.id,
          errorCode: switch (result.status) {
            AssistantToolExecutionStatus.failed => 'BUSINESS_EXECUTION_FAILED',
            AssistantToolExecutionStatus.cancelled =>
              'BUSINESS_EXECUTION_CANCELLED',
            AssistantToolExecutionStatus.unknown => 'BUSINESS_EXECUTION_UNKNOWN',
            AssistantToolExecutionStatus.succeeded ||
            AssistantToolExecutionStatus.noResult => null,
          },
        );
      } catch (_) {
        executionWatch.stop();
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.failed,
          durationMs: executionWatch.elapsedMilliseconds,
          toolId: tool.id,
          errorCode: 'BUSINESS_EXECUTION_FAILED',
        );
        rethrow;
      }
    } else {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'ARGUMENT_VALIDATION_FAILED',
      );
      result = AssistantToolResult(
            toolId: tool.id,
            title: tool.title,
            status: AssistantToolExecutionStatus.failed,
            values: {'参数错误': argumentErrors.join('；')},
            arguments: request.values,
            disclaimer: '参数校验未通过；本次没有执行工具。',
          );
    }
    final presentation = HeadlessToolResultHandler.handle(
      userText: userText,
      toolId: tool.id,
      toolTitle: tool.title,
      expectedArguments: request.values,
      result: result,
      aiReady: _status?.ready == true && !_statusUnknown,
    );
    final contractErrors = presentation.contractErrors;
    if (contractErrors.isNotEmpty) {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.failed,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      if (mounted) {
        setState(() {
          _error = 'Headless 工具结果未通过契约校验：${contractErrors.join('；')}';
        });
      }
      if (!_hasPendingHeadlessToolArguments()) _pendingToolOrigin = null;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      return;
    }
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.resultValidation,
      status: AiTraceStatus.succeeded,
      toolId: tool.id,
    );

    if (tool.id == 'dream') {
      _pendingDreamArguments =
          presentation.needsDreamFollowUp ? request : null;
    }

    if (presentation.needsBirthplaceFollowUp) {
      if (tool.id == 'bazi') {
        _pendingBaziArguments = request;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
      } else if (tool.id == 'ziwei') {
        _pendingZiweiArguments = request;
        _pendingBaziArguments = null;
        _pendingGuanshaArguments = null;
      } else {
        _pendingGuanshaArguments = request;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
      }
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      final clarification = presentation.responseText;
      setState(() {
        _lastEffectiveMode = mode;
        _messages
          ..add(_InterviewMessage(text: userText, isUser: true))
          ..add(_InterviewMessage(text: clarification, isUser: false));
        _error = null;
      });
      _inputController.clear();
      final persisted = await _persistSuccessfulTurn(
        userText: userText,
        assistantText: clarification,
        mode: mode,
        toolId: tool.id,
        toolStatus: presentation.toolStatusForPersistence,
        toolArguments: presentation.argumentsForPersistence,
        traceId: traceContext.traceId,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.persistence,
        status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
        toolId: tool.id,
        errorCode: persisted ? null : 'PERSISTENCE_FAILED',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: tool.id,
      );
      _scrollToBottom();
      return;
    }

    final response = presentation.responseText;
    final canInterpret = presentation.canInterpret;
    final autoInterpret = presentation.autoInterpret;
    // Fail-closed: only a validated SUCCEEDED result may carry source IDs into
    // the timeline/persistence. UNKNOWN/FAILED/CANCELLED results never become
    // citable evidence.
    final displaySourceIds =
        result.status == AssistantToolExecutionStatus.succeeded
            ? presentation.sourceIds
            : const <String>[];
    final needsTcmKnowledge = _needsTcmKnowledgeForTool(mode, tool.id);
    final retrievalQuery = needsTcmKnowledge
        ? _tcmToolKnowledgeQueryForResult(userText, tool)
        : null;
    final interpretationPrompt = presentation.interpretationPrompt;
    setState(() {
      _lastEffectiveMode = mode;
      _messages
        ..add(_InterviewMessage(text: userText, isUser: true))
        ..add(_InterviewMessage(
          text: response,
          isUser: false,
          includeInModelContext: false,
          sourceIds: displaySourceIds,
          actionLabel: canInterpret && !autoInterpret ? 'AI总结解读' : null,
          onAction: canInterpret && !autoInterpret
              ? () => unawaited(_requestAssistantResultInterpretation(
                    prompt: interpretationPrompt,
                    mode: mode,
                    retrievalQuery: retrievalQuery,
                    toolId: presentation.needsDreamFollowUp ? null : tool.id,
                    toolStatus: presentation.needsDreamFollowUp ? null : presentation.toolStatusForPersistence,
                    sourceIds: displaySourceIds,
                    toolResult: result,
                  ))
              : null,
        ));
      _error = null;
    });
    _inputController.clear();
    final persisted = await _persistSuccessfulTurn(
      userText: userText,
      assistantText: response,
      mode: mode,
      toolId: tool.id,
      toolStatus: presentation.toolStatusForPersistence,
      sourceIds: displaySourceIds,
      toolArguments: presentation.argumentsForPersistence,
      traceId: traceContext.traceId,
      assistantReplayable: false,
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.persistence,
      status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
      toolId: tool.id,
      sourceIds: displaySourceIds,
      errorCode: persisted ? null : 'PERSISTENCE_FAILED',
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.finalRender,
      status: AiTraceStatus.succeeded,
      toolId: tool.id,
      sourceIds: displaySourceIds,
    );
    if (!_hasPendingHeadlessToolArguments()) _pendingToolOrigin = null;
    _scrollToBottom();
    if (autoInterpret && mounted) {
      await _requestAssistantResultInterpretation(
        prompt: interpretationPrompt,
        mode: mode,
        retrievalQuery: retrievalQuery,
        toolId: presentation.needsDreamFollowUp ? null : tool.id,
        toolStatus: presentation.needsDreamFollowUp ? null : presentation.toolStatusForPersistence,
        sourceIds: displaySourceIds,
        toolResult: result,
        showPromptInTimeline: false,
        allowWhileSending: true,
      );
    }
  }

  String _planToolTitle(
    List<AssistantToolDefinition> tools,
    String toolId,
  ) {
    for (final tool in tools) {
      if (tool.id == toolId) return tool.title;
    }
    return toolId;
  }

  Future<void> _executeHeadlessToolPlan(
    String userText,
    ToolExecutionPlan plan,
    List<AssistantToolDefinition> tools, {
    required AssistantMode mode,
    required AiTraceContext traceContext,
  }) async {
    _pendingToolOrigin = plan.origin;
    _pendingToolSelection = false;
    final route = 'headless_plan:${plan.steps.map((step) => step.toolId).join(',')}';
    
    for (final step in plan.steps) {
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.argumentValidation,
        status: AiTraceStatus.succeeded,
        toolId: step.toolId,
      );
    }

    final watch = Stopwatch()..start();
    final execution = await const HeadlessToolDispatcher().executePlan(
      plan: plan,
      executorOverride: widget.testHeadlessToolExecutor,
    );
    watch.stop();

    if (execution.status != HeadlessToolPlanExecutionStatus.completed) {
      const errorCode = 'EXECUTION_PLAN_INVALID';
      const refusal =
          '完整计划未通过 Headless 执行器注册校验，没有执行任何工具。请重新发起该操作。';
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.businessExecution,
        status: AiTraceStatus.notStarted,
        durationMs: watch.elapsedMilliseconds,
        route: route,
        errorCode: errorCode,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.notApplicable,
        route: route,
        errorCode: errorCode,
      );
      final stepMetadata = [
        for (final step in plan.steps)
          AssistantToolPlanStepMetadata(
            toolId: step.toolId,
            capabilityId: step.capabilityId,
            title: _planToolTitle(tools, step.toolId),
            status: 'NOT_STARTED',
            arguments: step.arguments,
          ),
      ];
      if (mounted) {
        setState(() {
          _lastEffectiveMode = mode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: refusal, isUser: false));
          _sending = false;
          _error = null;
        });
      }
      _inputController.clear();
      final persisted = await _persistSuccessfulTurn(
        userText: userText,
        assistantText: refusal,
        mode: mode,
        toolStatus: errorCode,
        traceId: traceContext.traceId,
        toolPlanSteps: stepMetadata,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.persistence,
        status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
        route: route,
        errorCode: persisted ? null : 'PERSISTENCE_FAILED',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        route: route,
        errorCode: errorCode,
      );
      _pendingToolOrigin = null;
      _scrollToBottom();
      return;
    }

    final presentation = HeadlessToolPlanResultHandler.handle(
      userText: userText,
      plan: plan,
      tools: tools,
      execution: execution,
      aiReady: _status?.ready == true && !_statusUnknown,
    );
    final hasUnknownExecution = presentation.steps.any(
      (step) => step.result?.status == AssistantToolExecutionStatus.unknown,
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.businessExecution,
      status: presentation.allStepsSucceeded
          ? AiTraceStatus.succeeded
          : hasUnknownExecution
              ? AiTraceStatus.unknown
              : AiTraceStatus.failed,
      route: route,
      durationMs: watch.elapsedMilliseconds,
      errorCode: presentation.allStepsSucceeded
          ? null
          : hasUnknownExecution
              ? 'BUSINESS_EXECUTION_UNKNOWN'
              : 'PLAN_PARTIAL_OR_STEP_FAILED',
    );

    for (var index = 0; index < plan.steps.length; index++) {
      final step = plan.steps[index];
      final stepPresentation = presentation.steps[index];
      final result = stepPresentation.result;
      final errorCode = !stepPresentation.executed
          ? 'PRIOR_STEP_NOT_SUCCESSFUL'
          : stepPresentation.contractErrors.isNotEmpty
              ? 'RESULT_CONTRACT_INVALID'
              : result?.status == AssistantToolExecutionStatus.failed
                  ? 'BUSINESS_EXECUTION_FAILED'
                  : result?.status == AssistantToolExecutionStatus.cancelled
                      ? 'BUSINESS_EXECUTION_CANCELLED'
                      : result?.status == AssistantToolExecutionStatus.unknown
                          ? 'BUSINESS_EXECUTION_UNKNOWN'
                          : result?.status == AssistantToolExecutionStatus.noResult
                              ? 'BUSINESS_NO_RESULT'
                              : null;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.businessExecution,
        status: !stepPresentation.executed
            ? AiTraceStatus.notStarted
            : switch (result?.status) {
                AssistantToolExecutionStatus.succeeded ||
                AssistantToolExecutionStatus.noResult => AiTraceStatus.succeeded,
                AssistantToolExecutionStatus.failed ||
                AssistantToolExecutionStatus.cancelled => AiTraceStatus.failed,
                AssistantToolExecutionStatus.unknown || null => AiTraceStatus.unknown,
              },
        toolId: step.toolId,
        errorCode: errorCode,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: !stepPresentation.executed
            ? AiTraceStatus.notStarted
            : stepPresentation.contractErrors.isNotEmpty
                ? AiTraceStatus.failed
                : AiTraceStatus.succeeded,
        toolId: step.toolId,
        errorCode: stepPresentation.contractErrors.isEmpty
            ? null
            : 'RESULT_CONTRACT_INVALID',
      );
    }

    final followUp = presentation.followUp;
    if (followUp != null) {
      final step = plan.steps.firstWhere((item) => item.toolId == followUp.toolId);
      final request = AssistantToolArguments(
        toolId: step.toolId,
        values: step.arguments,
      );
      if (followUp.kind == HeadlessToolFollowUpKind.dreamClarification) {
        _pendingDreamArguments = request;
      } else if (followUp.kind ==
          HeadlessToolFollowUpKind.birthplaceClarification) {
        if (step.toolId == 'bazi') {
          _pendingBaziArguments = request;
          _pendingZiweiArguments = null;
          _pendingGuanshaArguments = null;
        } else if (step.toolId == 'ziwei') {
          _pendingZiweiArguments = request;
          _pendingBaziArguments = null;
          _pendingGuanshaArguments = null;
        } else if (step.toolId == 'guansha') {
          _pendingGuanshaArguments = request;
          _pendingBaziArguments = null;
          _pendingZiweiArguments = null;
        }
      }
    }

    // Fail-closed: a non-SUCCEEDED plan step never contributes sourceIds to
    // the timeline, persistence metadata or trace.
    final planDisplaySourceIds = <String>{
      for (final step in presentation.steps)
        if (step.contractErrors.isEmpty &&
            step.result?.status == AssistantToolExecutionStatus.succeeded)
          ...?step.presentation?.sourceIds,
    }.toList(growable: false);
    final stepMetadata = [
      for (final step in presentation.steps)
        AssistantToolPlanStepMetadata(
          toolId: step.toolId,
          capabilityId: step.capabilityId,
          title: _planToolTitle(tools, step.toolId),
          status: step.contractErrors.isNotEmpty
              ? 'RESULT_CONTRACT_INVALID'
              : step.presentation?.toolStatusForPersistence ??
                  step.result?.statusLabel ??
                  'NOT_EXECUTED',
          arguments: step.presentation?.argumentsForPersistence ?? step.arguments,
          sourceIds: step.contractErrors.isEmpty &&
                  step.result?.status == AssistantToolExecutionStatus.succeeded
              ? step.presentation?.sourceIds ?? const []
              : const [],
        ),
    ];
    final planStatus = followUp != null
        ? 'PLAN_AWAITING_PARAMETERS'
        : presentation.allStepsSucceeded
            ? 'PLAN_SUCCEEDED'
            : hasUnknownExecution
                ? 'PLAN_UNKNOWN'
                : 'PLAN_PARTIAL';
    final response = presentation.responseText;
    final autoInterpret = presentation.autoInterpret;
    final planInterpretationPrompt = presentation.canInterpret
        ? [
            '请按原计划顺序分别解释本轮 App 已执行并返回的各个结构化工具结果（executionResults）。',
            '用户要的是结果解释，不是执行流程汇报；不要复述工具名称、内部能力标识、执行状态枚举、内部参数键名、执行过程、来源标识或系统说明。',
            '请直接说明每项结果的实际输入值、关键输出、字段含义、字段间关系和结果口径；不得合并不同结果的字段，缺失字段标记 MISSING；不得重算、篡改或补造结果。',
            ...presentation.steps
                .map((step) => step.presentation?.interpretationPrompt.trim() ?? '')
                .where((prompt) => prompt.isNotEmpty),
          ].join('\n\n')
        : presentation.interpretationPrompt;
    final planExecutionResults = <ReasoningExecutionResult>[];
    for (var index = 0; index < presentation.steps.length; index++) {
      final stepResult = presentation.steps[index].result;
      if (stepResult == null || presentation.steps[index].contractErrors.isNotEmpty) {
        continue;
      }
      final projected = ToolResultReasoningProjection.tryProject(
        result: stepResult,
        invocationId:
            'plan-${traceContext.traceId ?? DateTime.now().toUtc().microsecondsSinceEpoch}-$index',
      );
      if (projected != null) planExecutionResults.add(projected);
    }
    if (mounted) {
      setState(() {
        _lastEffectiveMode = mode;
        _messages.add(_InterviewMessage(
          text: response,
          isUser: false,
          includeInModelContext: false,
          sourceIds: planDisplaySourceIds,
          actionLabel: presentation.canInterpret && !autoInterpret
              ? 'AI总结解读'
              : null,
          onAction: presentation.canInterpret && !autoInterpret
              ? () => unawaited(_requestAssistantResultInterpretation(
                    prompt: planInterpretationPrompt,
                    mode: mode,
                    toolStatus: planStatus,
                    sourceIds: planDisplaySourceIds,
                    executionResults: planExecutionResults,
                  ))
              : null,
        ));
        _sending = false;
        _error = presentation.contractErrors.isEmpty
            ? null
            : '部分工具结果未完整返回；未展示不可信结果，也不会交给 AI 解读。';
      });
    }
    _inputController.clear();
    final persisted = await _persistSuccessfulTurn(
      userText: userText,
      assistantText: response,
      mode: mode,
      toolStatus: planStatus,
      sourceIds: planDisplaySourceIds,
      traceId: traceContext.traceId,
      toolPlanSteps: stepMetadata,
      assistantReplayable: false,
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.persistence,
      status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
      route: route,
      sourceIds: planDisplaySourceIds,
      errorCode: persisted ? null : 'PERSISTENCE_FAILED',
    );
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.finalRender,
      status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
      route: route,
      sourceIds: planDisplaySourceIds,
      errorCode:
          presentation.contractErrors.isEmpty ? null : 'RESULT_CONTRACT_INVALID',
    );
    if (followUp == null) _pendingToolOrigin = null;
    _scrollToBottom();

    if (autoInterpret && mounted) {
      await _requestAssistantResultInterpretation(
        prompt: planInterpretationPrompt,
        mode: mode,
        toolStatus: planStatus,
        sourceIds: planDisplaySourceIds,
        executionResults: planExecutionResults,
        showPromptInTimeline: false,
        allowWhileSending: true,
      );
    }
  }

  /// Build a concise parameter follow-up that asks only the single most
  /// important missing field for [tool], with any already-recognized values and
  /// invalid fields kept short. Used by in-chat headless tools so a missing
  /// parameter never becomes a form-like list of every required field.
  String _primaryMissingClarification({
    required AssistantToolDefinition tool,
    required AssistantToolArguments request,
    required String lead,
    List<String> suppliedParameters = const [],
    List<String> invalidParameterErrors = const [],
    List<String> extraNotes = const [],
    String? forcedMissingLabel,
    String? forcedMissingPrompt,
  }) {
    final primary = AssistantConversationOrchestrator.primaryMissingParameter(
      tool,
      request.values,
    );
    final missingLabel = forcedMissingLabel ?? primary?.label;
    final missingPrompt = forcedMissingPrompt ??
        (primary == null
            ? null
            : AssistantConversationOrchestrator.missingParameterPrompt(
                tool,
                primary,
              ));
    return [
      lead,
      if (suppliedParameters.isNotEmpty)
        '已识别的信息：${suppliedParameters.join('；')}。',
      if (invalidParameterErrors.isNotEmpty)
        '以下信息需要更正：${invalidParameterErrors.join('；')}。',
      if (missingLabel != null)
        '目前还缺少：$missingLabel。${missingPrompt ?? ''}',
      ...extraNotes,
    ].join('\n');
  }

  Future<void> _requestTool(
    String userText,
    AssistantToolDefinition tool, {
    required InvocationOrigin origin,
    AssistantMode? mode,
    AiTraceContext? traceContext,
    AssistantToolArguments? arguments,
  }) async {
    final activeTraceContext = traceContext ??
        _traceRecorder.start(
          stage: AiTraceStage.input,
          route: 'manual_tool',
          mode: (mode ?? _assistantMode).name,
        );
        if (traceContext == null) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'manual_tool',
        mode: (mode ?? _assistantMode).name,
        toolId: tool.id,
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'manual_tool',
        mode: (mode ?? _assistantMode).name,
        toolId: tool.id,
      );
    }
    if (tool.id == 'structured_diagnosis') {
      await _startInlineTcmInterview(
        initialUserMessage: userText,
        traceContext: activeTraceContext,
      );
      return;
    }
    _pendingToolOrigin = origin;
    _pendingToolSelection = false;
    if (tool.id != 'bazi') _pendingBaziArguments = null;
    if (tool.id != 'ziwei') _pendingZiweiArguments = null;
    if (tool.id != 'guansha') _pendingGuanshaArguments = null;
    if (tool.id != 'meihua') _pendingMeihuaArguments = null;
    if (tool.id != 'chenggu') _pendingChengguArguments = null;
    if (tool.id != 'huangdi_siji') _pendingHuangdiSijiArguments = null;
    if (tool.id != 'xiaoliuren') _pendingXiaoliurenArguments = null;
    if (tool.id != 'yijing') _pendingYiJingArguments = null;
    if (tool.id != 'dosage') _pendingDosageArguments = null;
    if (tool.id != 'ziwu_liuzhu') _pendingZiWuArguments = null;
    if (tool.id != 'dream') _pendingDreamArguments = null;
    if (tool.id != 'shousheng_debt') _pendingShoushengDebtArguments = null;
    if (tool.id != 'saved_charts') _pendingSavedChartsArguments = null;
    final activeMode = mode ??
        (tool.modes.contains(AssistantMode.metaphysics)
            ? AssistantMode.metaphysics
            : tool.modes.contains(AssistantMode.tools)
                ? AssistantMode.tools
                : AssistantMode.consultation);
    if (AssistantToolRouter.isExplicitNavigationTo(tool, userText)) {
      // Explicit "打开…/进入…" navigation always opens the existing Page Tool
      // directly. Required-parameter headless flows must not intercept a
      // navigation request with a parameter clarification, and the model must
      // not be asked to explain before the requested page opens.
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'explicit_page_tool',
        mode: activeMode.name,
        toolId: tool.id,
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.toolExecution,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        route: 'page_tool',
      );
      setState(() {
        _lastEffectiveMode = activeMode;
        _messages.add(_InterviewMessage(text: userText, isUser: true));
        _error = null;
      });
      _inputController.clear();
      _scrollToBottom();
      await _openTool(
        tool,
        mode: activeMode,
        arguments: arguments,
        traceContext: activeTraceContext,
        pageOwnsInput: true,
        pendingUserText: userText,
        pendingOrigin: origin,
      );
      return;
    }
    if (tool.id == 'saved_charts' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final currentArguments = arguments ??
          AssistantConversationOrchestrator.argumentsFor(tool, userText);
      final mergedValues = <String, String>{
        ...?_pendingSavedChartsArguments?.values,
        ...currentArguments.values,
      };
      final charts = await (widget.testSavedChartsLoader ??
          ToolArgumentSupport.loadSavedCharts)();
      final selectedId = ToolArgumentSupport.resolveSavedChartRecordId(
        userText,
        charts,
        pendingArguments: mergedValues,
      );
      final mentionsBazi = RegExp(r'八字|四柱|子平').hasMatch(userText);
      final mentionsZiwei = RegExp(r'紫微|斗数').hasMatch(userText);
      final chartType = mentionsBazi && mentionsZiwei
          ? null
          : ToolArgumentSupport.resolveSavedChartType(
              userText,
              pendingChartType: mergedValues['chart_type'],
            );
      final selectedCharts = selectedId == null
          ? const <SavedChart>[]
          : charts.where((chart) => chart.id == selectedId).toList();
      final selectedChart =
          selectedCharts.length == 1 ? selectedCharts.single : null;

      if (charts.isEmpty) {
        _pendingSavedChartsArguments = null;
        const reply =
            '当前命盘库没有已保存的命盘记录。可以先在八字或紫微排盘页计算后选择“添加到命盘库”。';
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: reply,
          mode: activeMode,
          toolId: 'saved_charts',
          toolStatus: AssistantToolExecutionStatus.noResult.name.toUpperCase(),
          toolArguments: mergedValues,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.succeeded,
          toolId: 'saved_charts',
          errorCode: 'SAVED_CHART_LIBRARY_EMPTY',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: 'saved_charts',
          errorCode: 'NO_SAVED_CHARTS',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'saved_charts',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'saved_charts',
        );
        _scrollToBottom();
        return;
      }

      if (selectedChart == null || chartType == null) {
        final pendingValues = <String, String>{
          if (selectedChart != null) 'saved_chart_id': selectedChart.id.toString(),
          if (chartType != null) 'chart_type': chartType,
        };
        final request = AssistantToolArguments(
          toolId: 'saved_charts',
          values: Map<String, String>.unmodifiable(pendingValues),
        );
        _pendingSavedChartsArguments = request;
        final selectedLine = selectedChart == null
            ? ToolArgumentSupport.formatSavedChartChoices(charts)
            : '已选中：ID ' + selectedChart.id.toString() + '｜' + selectedChart.name + '。';
        final clarification = [
          '我会在当前对话中读取你选择的本地保存记录，并调用 App 原有排盘引擎重新计算；不会把全部个人记录交给模型。',
          if (selectedChart == null) ...[
            selectedLine,
            '请回复列表中的记录 ID；如果你已知完整名称，也可直接输入，或明确说“最近保存的”。',
          ],
          if (selectedChart != null)
            '请明确选择排盘类型：八字，或紫微斗数。',
          if (mentionsBazi && mentionsZiwei)
            '你同时提到八字和紫微，请明确选择其中一种。',
          '记录选择和排盘类型都明确后，App 才会执行重算。发送“取消命盘查询”可结束本次操作。',
        ].join('\n');
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: 'saved_charts',
          errorCode: 'SAVED_CHART_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: 'saved_charts',
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: 'saved_charts',
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'saved_charts',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'saved_charts',
        );
        _scrollToBottom();
        return;
      }

      final request = AssistantToolArguments(
        toolId: 'saved_charts',
        values: Map<String, String>.unmodifiable({
          'saved_chart_id': selectedChart.id.toString(),
          'chart_type': chartType,
        }),
      );
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingSavedChartsArguments = request;
        setState(() {
          _error = '保存命盘参数需要重新确认：' + argumentErrors.join('；');
        });
        return;
      }
      _pendingSavedChartsArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'guansha' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final currentArguments = arguments ??
          AssistantConversationOrchestrator.argumentsFor(tool, userText);
      var request = AssistantToolArguments(
        toolId: 'guansha',
        values: Map<String, String>.unmodifiable({
          ...?_pendingGuanshaArguments?.values,
          ...currentArguments.values,
        }),
      );
      var argumentErrors = request.validateAgainst(tool);
      final missingKeys = tool.parameters
          .where((parameter) =>
              parameter.isRequired &&
              (request[parameter.key]?.trim().isEmpty ?? true))
          .map((parameter) => parameter.key)
          .toSet();
      final slotTraceId = activeTraceContext.traceId;
      if (argumentErrors.isNotEmpty &&
          _status?.ready == true &&
          slotTraceId != null &&
          AssistantConversationOrchestrator.shouldUseBaziSlotModel(
            userText,
            missingKeys,
          )) {
        setState(() => _sending = true);
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.notStarted,
          route: 'bazi_slot_extraction',
          toolId: tool.id,
        );
        try {
          // Use the existing evidence-bound Bazi slot extractor for the
          // identical birth fields. Model output remains a candidate only;
          // LocalAiBaziSlotDraft and the tool schema validate it before use.
          final draft = await _service.extractBaziSlotsWithTrace(
            query: userText,
            missingKeys: missingKeys,
            traceId: slotTraceId,
          );
          request = AssistantToolArguments(
            toolId: tool.id,
            values: {
              ...request.values,
              ...draft.values,
            },
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            backend: draft.backend,
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            backend: draft.backend,
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_evidence_validation',
            toolId: tool.id,
          );
        } catch (error) {
          // Advisory extraction failure falls back to deterministic
          // clarification. Unverified model values are never merged.
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.unknown,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            errorCode: 'GUANSHA_SLOT_EXTRACTION_FAILED',
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.failed,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            errorCode: 'GUANSHA_SLOT_OUTPUT_REJECTED',
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.notStarted,
            route: 'bazi_slot_evidence_validation',
            toolId: tool.id,
          );
        } finally {
          if (mounted) setState(() => _sending = false);
        }
        if (!mounted) return;
        argumentErrors = request.validateAgainst(tool);
      }
      if (argumentErrors.isNotEmpty) {
        _pendingGuanshaArguments = request;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                '${parameter.label}：${request[parameter.key]}')
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会直接在当前对话中调用 App 原有的小儿关煞规则，不需要跳转工具页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (userText.contains('农历') || userText.contains('阴历'))
              '当前 App 规则页要求公历出生日期；农历日期不会被当作公历，也不会由 AI 猜算转换。',
            '关煞内容是传统民俗文化文本，不代表疾病、健康风险或未来事件，不是医学诊断或治疗建议。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'GUANSHA_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingGuanshaArguments = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'shousheng_debt' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final currentArguments = arguments ??
          AssistantConversationOrchestrator.argumentsFor(tool, userText);
      final request = AssistantToolArguments(
        toolId: 'shousheng_debt',
        values: Map<String, String>.unmodifiable({
          ...?_pendingShoushengDebtArguments?.values,
          ...currentArguments.values,
        }),
      );
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingShoushengDebtArguments = request;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                parameter.label + '：' + request[parameter.key]!)
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会直接在当前对话中调用 App 原有受生债查询函数和本地数据表，不需要跳转工具页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (userText.contains('农历') || userText.contains('阴历'))
              '当前查询只接受公历出生日期；农历不会被当作公历，也不会由 AI 猜算或自动转换。',
            '两套本地表格口径不同；未明确选择前不会执行，也不会沿用页面默认体系。',
            '这是传统道教文献与民俗表格查询，不代表现实中存在需要偿还的债务或金额，也不构成宗教、捐献或财务建议。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'SHOUSHENG_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }

      _pendingShoushengDebtArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'dream' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final currentArguments = arguments ??
          AssistantConversationOrchestrator.argumentsFor(tool, userText);
      final mergedValues = <String, String>{
        ...?_pendingDreamArguments?.values,
        ...currentArguments.values,
      };
      final request = AssistantToolArguments(
        toolId: 'dream',
        values: Map<String, String>.unmodifiable(mergedValues),
      );
      if (request['dream_text']?.trim().isNotEmpty != true) {
        _pendingDreamArguments = request;
        const clarification =
            '我会直接在当前对话中检索 App 本地梦境资料。请描述梦中实际出现的事物和具体情节，例如看到了什么、发生了什么、场景或结局如何；仅说“帮我解梦”还不足以检索。资料属于传统民俗文本，不代表现实吉凶或未来预测。';
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'DREAM_DESCRIPTION_MISSING',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(const _InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingDreamArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }
    if (tool.id == 'ziwu_liuzhu' &&
        HeadlessToolDispatcher.hasExecutor(tool.id)) {
      // Do not trust a model-proposed timestamp or slot value. Re-extract
      // only values visible in the user's current text, and carry forward only
      // the previously persisted AWAITING_PARAMETERS slots.
      final carriedSlots =
          _pendingZiWuArguments?.values ?? const <String, String>{};
      final currentTextSlots = AssistantConversationOrchestrator.argumentsFor(
        tool,
        userText,
      );
      final request = AssistantToolArguments(
        toolId: 'ziwu_liuzhu',
        values: ToolArgumentSupport.prepareZiWuLiuZhuArguments({
          ...carriedSlots,
          ...currentTextSlots.values,
        }),
      );
      final argumentErrors = request.validateAgainst(tool);
      final businessErrors =
          ToolArgumentSupport.validateZiWuLiuZhuArguments(request.values);
      final date = request['date'];
      final time = request['time'];
      final missingParameters = <String>[
        if (date != null &&
            date != 'AMBIGUOUS_DATE_SELECTION' &&
            time == null &&
            request['at'] == null)
          '具体时刻（HH:mm）',
      ];
      final invalidParameterErrors = <String>[
        if (date == 'AMBIGUOUS_DATE_SELECTION')
          '你提供了多个日期，请明确一个公历日期',
        if (date == 'INVALID_DATE' ||
            (date != null &&
                date != 'AMBIGUOUS_DATE_SELECTION' &&
                date != 'INVALID_DATE' &&
                !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)))
          '公历日期无效，请使用 YYYY-MM-DD',
        if (time == 'AMBIGUOUS_TIME_SELECTION')
          '你提供了多个时刻，请明确一个 HH:mm 时刻',
        if (time != null &&
            time != 'AMBIGUOUS_TIME_SELECTION' &&
            !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time))
          '时刻无效，请使用 24 小时制 HH:mm',
      ];
      final executionErrors = [
        ...argumentErrors,
        ...businessErrors.where(
          (error) => !error.startsWith('缺少完整的设备本地日期和时间'),
        ),
      ];
      if (executionErrors.isNotEmpty ||
          missingParameters.isNotEmpty ||
          invalidParameterErrors.isNotEmpty) {
        _pendingZiWuArguments = request;
        _pendingDosageArguments = null;
        _pendingYiJingArguments = null;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        final suppliedParameters = <String>[
          if (date != null &&
              date != 'INVALID_DATE' &&
              date != 'AMBIGUOUS_DATE_SELECTION')
            '公历日期：$date',
          if (time != null &&
              time != 'AMBIGUOUS_TIME_SELECTION')
            '设备本地时刻：$time',
          if (request['at'] != null) '最终计算时间：${request['at']}',
        ];
        final clarification = [
          '我会在当前对话中调用 App 原有子午流注引擎，不需要打开时辰开穴页面。',
          if (suppliedParameters.isNotEmpty)
            '已识别的信息：${suppliedParameters.join('；')}。',
          if (missingParameters.isNotEmpty)
            '目前还缺少：${missingParameters.join('、')}。',
          if (invalidParameterErrors.isNotEmpty)
            invalidParameterErrors.join('；') + '。',
          if (missingParameters.isNotEmpty)
            '请补充精确到分钟的设备本地时刻，例如“10:30”；补齐后会按 App 原有口径计算。',
          '未指定日期和时刻时，App 使用设备当前本地时间；指定日期时必须同时提供时刻。',
          '计算口径固定为默认经度 120E、纬度 30N，子时按 23:00 换日，未启用真太阳时。',
          '结果是传统时辰开穴计算资料，不是疾病诊断、针刺处方或个体治疗建议。',
        ].join('\n');
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'ZIWU_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingZiWuArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'dosage' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final argumentErrors = request.validateAgainst(tool);
      final businessErrors =
          ToolArgumentSupport.validateDosageArguments(request.values);
      final primaryMissing =
          AssistantConversationOrchestrator.primaryMissingParameter(
        tool,
        request.values,
      );
      final missingParameters = <String>[
        if (primaryMissing != null) primaryMissing.label,
      ];
      final allErrors = [...argumentErrors, ...businessErrors];
      final invalidParameterErrors = allErrors
          .where((error) =>
              !error.startsWith('缺少必填参数：') &&
              !error.startsWith('缺少换算数值') &&
              !error.startsWith('缺少原始单位') &&
              !(primaryMissing?.key == 'standard' &&
                  error.contains('必须明确选择汉制')))
          .toSet()
          .toList(growable: false);
      if (allErrors.isNotEmpty || missingParameters.isNotEmpty) {
        _pendingYiJingArguments = null;
        _pendingDosageArguments = request;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        final suppliedParameters = <String>[
          if (request['value']?.trim().isNotEmpty == true)
            '数值：${request['value']}',
          if (request['unit']?.trim().isNotEmpty == true &&
              request['unit'] != 'AMBIGUOUS_UNIT_SELECTION')
            '原始单位：${request['unit']}',
          if (request['standard']?.trim().isNotEmpty == true &&
              request['standard'] != 'AMBIGUOUS_STANDARD_SELECTION')
            '度量标准：${DosageConversionService.standardLabel(request['standard']!)}',
        ];
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有经方度量衡单位换算函数，不需要打开换算器页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: const [
            '支持重量单位：两、铢、斤、石、钱；容量单位：升、合、圭、撮；长度单位：尺、寸。',
            '本工具只把单位换算为克、毫升或厘米，不计算处方、药物剂量或个人用药建议。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'DOSAGE_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingDosageArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    // Only auto-execute a Headless calculator when the user supplied its
    // explicit date argument. Without a date, preserve the existing Page Tool
    // flow so a broad "how is it calculated?" request is not silently run for
    // today's date.
    if (tool.id == 'solar_terms' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      // A generic current-term request is valid with no slot. A named term is
      // deterministically extracted by AssistantConversationOrchestrator.
      // The executor owns current-term calculation and knowledge-asset lookup.
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: arguments ?? AssistantToolArguments(toolId: tool.id),
      );
      return;
    }

    if (tool.id == 'huangdi_siji' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingHuangdiSijiArguments = request;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                parameter.label + '：' + request[parameter.key]!)
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final unsupportedLunarDate =
            request['birth_date'] == 'LUNAR_DATE_NOT_SUPPORTED';
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有黄帝四季歌本地算法和数据表，不需要打开工具页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (unsupportedLunarDate)
              '现有页面按公历日期换算农历月份；请提供公历日期，不会把农历日期当作公历或自行猜测换算。',
            '未提供的日期或时间不会使用页面示例值或默认值；结果会回显实际采用的农历月份、季节口径和时辰。',
            '四季歌属于传统民俗文化资料，仅作文化参考，不是科学预测或生活决策依据。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'HUANGDI_SIJI_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      _pendingGuanshaArguments = null;
      _pendingMeihuaArguments = null;
      _pendingChengguArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'chenggu' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingChengguArguments = request;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        _pendingGuanshaArguments = null;
        _pendingMeihuaArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                parameter.label + '：' + request[parameter.key]!)
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final unsupportedLunarDate =
            request['birth_date'] == 'LUNAR_DATE_NOT_SUPPORTED';
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有称骨算法，不需要跳转到称骨页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (unsupportedLunarDate)
              '原页面使用公历出生日期；请提供公历日期，App 不会把农历日期直接当作公历，也不会自行猜测换算。',
            '称骨计算沿用 App 当前已保存的真太阳时和早晚子时设置；不会使用页面示例生日或默认中午时间。',
            '称骨歌诀属于传统民俗文化资料，不是科学预测或生活决策依据。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'CHENGGU_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingChengguArguments = null;
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      _pendingGuanshaArguments = null;
      _pendingMeihuaArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'ziwei' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingZiweiArguments = request;
        _pendingBaziArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                '${parameter.label}：${request[parameter.key]}')
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final unsupportedLunarDate =
            request['birth_date'] == 'LUNAR_DATE_NOT_SUPPORTED';
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有紫微斗数本地排盘引擎，不需要打开排盘页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (unsupportedLunarDate)
              '紫微排盘入口要求公历出生日期；请提供公历日期，不会把农历日期当作公历，也不会自行推算或猜测。',
            '出生地必须能在 App 城市目录中唯一识别；不会使用页面示例生日、默认性别或默认经纬度。真太阳时和早晚子时按 App 当前设置执行。',
            '紫微斗数属于传统术数文化参考，不是科学预测，不用于医疗、法律或投资决策。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'ZIWEI_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = argumentErrors.join('；');
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingZiweiArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'bazi' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      var request = arguments ?? AssistantToolArguments(toolId: tool.id);
      var argumentErrors = request.validateAgainst(tool);
      final missingKeys = tool.parameters
          .where((parameter) =>
              parameter.isRequired &&
              (request[parameter.key]?.trim().isEmpty ?? true))
          .map((parameter) => parameter.key)
          .toSet();
      final slotTraceId = activeTraceContext.traceId;
      if (argumentErrors.isNotEmpty &&
          _status?.ready == true &&
          slotTraceId != null &&
          AssistantConversationOrchestrator.shouldUseBaziSlotModel(
            userText,
            missingKeys,
          )) {
        setState(() => _sending = true);
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.notStarted,
          route: 'bazi_slot_extraction',
          toolId: tool.id,
        );
        try {
          final draft = await _service.extractBaziSlotsWithTrace(
            query: userText,
            missingKeys: missingKeys,
            traceId: slotTraceId,
          );
          request = AssistantToolArguments(
            toolId: tool.id,
            values: {
              ...request.values,
              ...draft.values,
            },
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            backend: draft.backend,
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            backend: draft.backend,
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.succeeded,
            route: 'bazi_slot_evidence_validation',
            toolId: tool.id,
          );
        } catch (error) {
          // Slot extraction is advisory. Invalid JSON, weak evidence, or Native
          // failure falls back to the deterministic missing-field prompt.
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.unknown,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            errorCode: 'BAZI_SLOT_EXTRACTION_FAILED',
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.failed,
            route: 'bazi_slot_extraction',
            toolId: tool.id,
            errorCode: 'BAZI_SLOT_OUTPUT_REJECTED',
          );
          await _traceRecorder.record(
            activeTraceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.notStarted,
            route: 'bazi_slot_evidence_validation',
            toolId: tool.id,
          );
        } finally {
          if (mounted) setState(() => _sending = false);
        }
        if (!mounted) return;
        argumentErrors = request.validateAgainst(tool);
      }
      if (argumentErrors.isNotEmpty) {
        _pendingBaziArguments = request;
        _pendingZiweiArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                '${parameter.label}：${request[parameter.key]}')
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 本地八字排盘，不需要跳转到排盘页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: const [
            '注意：出生日期使用公历；出生时间使用出生地当地钟表时间（24 小时制 HH:mm）。本地引擎按出生地经度执行真太阳时校正，不处理历史时区或夏令时换算；不会使用示例日期、默认性别或默认经纬度。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'BAZI_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = argumentErrors.join('；');
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    // All three existing Meihua methods now use the same in-chat executor.
    // Method-specific values are still collected and validated before execution.
    if (tool.id == 'meihua' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final now = DateTime.now();
      var request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final method = request['method'];
      final values = <String, String>{...request.values};
      if (method != null && request['date'] == null) {
        values['date'] = '${now.year.toString().padLeft(4, '0')}-'
            '${now.month.toString().padLeft(2, '0')}-'
            '${now.day.toString().padLeft(2, '0')}';
      }
      if (method == 'time' && request['hour_branch'] == null) {
        const branches = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
        final branchIndex = ((now.hour.clamp(0, 23) + 1) ~/ 2) % 12;
        values['hour_branch'] = branches[branchIndex];
      }
      request = AssistantToolArguments(
        toolId: tool.id,
        values: Map<String, String>.unmodifiable(values),
      );

      final argumentErrors = request.validateAgainst(tool);
      final primaryMissing =
          AssistantConversationOrchestrator.primaryMissingParameter(
        tool,
        request.values,
      );
      final missingParameters = <String>[
        if (primaryMissing != null) primaryMissing.label,
      ];
      final needsClarification = argumentErrors.isNotEmpty ||
          missingParameters.isNotEmpty;
      if (needsClarification) {
        _pendingMeihuaArguments = request;
        _pendingHuangdiSijiArguments = null;
        _pendingXiaoliurenArguments = null;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        final methodLabel = switch (method) {
          'number' => '数字起卦',
          'time' => '时间起卦',
          'random' => '随机起卦',
          _ => null,
        };
        final suppliedParameters = <String>[
          if (methodLabel != null) '起卦方式：$methodLabel',
          for (final parameter in tool.parameters)
            if (parameter.key != 'method' &&
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
              '${parameter.label}：${request[parameter.key]}',
        ];
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '三种梅花起卦方式都可以直接在当前对话中完成，使用 App 原有本地算法，不需要跳转页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (method == 'time')
              '时间起卦沿用 App 页面口径；未指定日期或时辰时，使用设备本地当天和当前时辰，并在结果中回显。',
            if (method == 'random')
              '随机起卦由 App 本地随机数生成上卦、下卦和动爻，模型不会生成卦象。',
            if (userText.contains('农历') || userText.contains('阴历'))
              '当前起卦日期参数使用公历；不会把农历日期误当成公历或自动换算。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'MEIHUA_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }

      _pendingMeihuaArguments = null;
      _pendingChengguArguments = null;
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'xiaoliuren' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final argumentErrors = request.validateAgainst(tool);
      if (argumentErrors.isNotEmpty) {
        _pendingXiaoliurenArguments = request;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        final suppliedParameters = tool.parameters
            .where((parameter) =>
                !AssistantConversationOrchestrator.isMissingOrSentinelValue(
                  request[parameter.key],
                ))
            .map((parameter) =>
                '${parameter.label}：${request[parameter.key]}')
            .toList(growable: false);
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final lunarDate = request['date'] == 'LUNAR_DATE_NOT_SUPPORTED';
        final ambiguousDate = request['date'] == 'AMBIGUOUS_DATE_SELECTION';
        final ambiguousHour = request['hour'] == 'AMBIGUOUS_HOUR_SELECTION';
        final ambiguousRule = request['rule'] == 'AMBIGUOUS_RULE_SELECTION';
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有的小六壬排课纯函数，不需要打开工具页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (lunarDate)
              '小六壬此入口要求公历日期；不会把农历日期当作公历，也不会自行猜测换算。',
            if (ambiguousDate) '你提到了多个日期，请明确本次起课使用哪一天。',
            if (ambiguousHour) '你提到了多个时辰，请明确选择其中一个。',
            if (ambiguousRule) '你提到了两种起课口径，请明确选择其中一种。',
            '两种口径的月初一落宫规则不同；App 会按你明确选择的口径计算，不会替你默认选择。',
            '结果属于传统民俗文化参考，不是事实预测或吉凶指令，不用于医疗、法律、投资或其他重要决策。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'XIAOLIUREN_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingXiaoliurenArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    if (tool.id == 'yijing' && HeadlessToolDispatcher.hasExecutor(tool.id)) {
      var request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final method = request['method'];
      // Device time and random coin outcomes are generated only by the App,
      // after the user explicitly selects one of these methods.
      if (method == 'time' || method == 'coins') {
        request = AssistantToolArguments(
          toolId: 'yijing',
          values: ToolArgumentSupport.prepareYiJingArguments(request.values),
        );
      }
      final argumentErrors = request.validateAgainst(tool);
      final primaryMissing =
          AssistantConversationOrchestrator.primaryMissingParameter(
        tool,
        request.values,
      );
      final missingParameters = <String>[
        if (primaryMissing != null) primaryMissing.label,
      ];
      final needsClarification =
          argumentErrors.isNotEmpty || missingParameters.isNotEmpty;
      if (needsClarification) {
        _pendingYiJingArguments = request;
        _pendingXiaoliurenArguments = null;
        _pendingMeihuaArguments = null;
        _pendingChengguArguments = null;
        _pendingHuangdiSijiArguments = null;
        _pendingBaziArguments = null;
        _pendingZiweiArguments = null;
        final methodLabel = switch (method) {
          'number' => '数字起卦',
          'time' => '当前时间起卦',
          'manual' => '手动选卦',
          'coins' => '铜钱摇卦',
          _ => null,
        };
        final suppliedParameters = <String>[
          if (methodLabel != null) '起卦方式：$methodLabel',
          if (method == 'number' && request['first'] != null)
            '第一数：${request['first']}',
          if (method == 'number' && request['second'] != null)
            '第二数：${request['second']}',
          if (method == 'manual' && request['upper'] != null)
            '上卦先天数：${request['upper']}',
          if (method == 'manual' && request['lower'] != null)
            '下卦先天数：${request['lower']}',
          if (method == 'manual' && request['moving'] != null)
            '动爻：${request['moving']}',
        ];
        final invalidParameterErrors = argumentErrors
            .where((error) =>
                !error.startsWith('缺少必填参数：') &&
                !error.startsWith('未声明的参数：'))
            .toList(growable: false);
        final clarification = _primaryMissingClarification(
          tool: tool,
          request: request,
          lead: '我会在当前对话中调用 App 原有易经引擎，不需要打开工具页面。',
          suppliedParameters: suppliedParameters,
          invalidParameterErrors: invalidParameterErrors,
          extraNotes: [
            if (method == 'time')
              '按当前时间起卦会由 App 读取本机当前本地日期和时间，并把实际时刻写入结果与历史。',
            if (method == 'coins')
              '铜钱摇卦的六次投掷由 App 随机生成并保存真实六爻值；AI 不生成随机结果，历史回放使用同一组投掷值。',
            '易经结果属于传统文化学习参考，不是科学预测或确定性结论，不用于医疗、法律或投资决策。',
          ],
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'YIJING_PARAMETERS_INCOMPLETE',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.businessExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'AWAITING_PARAMETERS',
        );
        setState(() {
          _lastEffectiveMode = activeMode;
          _messages
            ..add(_InterviewMessage(text: userText, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: userText,
          assistantText: clarification,
          mode: activeMode,
          toolId: tool.id,
          toolStatus: 'AWAITING_PARAMETERS',
          toolArguments: request.values,
          traceId: activeTraceContext.traceId,
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: tool.id,
        );
        _scrollToBottom();
        return;
      }
      _pendingDosageArguments = null;
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: request,
      );
      return;
    }

    final explicitlyOpenYuxiajiPage = RegExp(
      r'(?:打开|进入|跳转到|去到).{0,16}(?:玉匣灵兆|玉匣记)',
    ).hasMatch(userText);
    final requiresObservedYuxiajiInput = RegExp(
      r'(?:鸦鸣鹊噪|鸦鸣|鹊噪|占灯花|灯花)',
    ).hasMatch(userText);
    if (tool.id == 'yuxiaji_omen' &&
        HeadlessToolDispatcher.hasExecutor(tool.id) &&
        !explicitlyOpenYuxiajiPage &&
        !requiresObservedYuxiajiInput) {
      // The current local time is generated by the App executor. Keep the
      // original page for special methods requiring extra observed inputs.
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: arguments ?? AssistantToolArguments(toolId: tool.id),
      );
      return;
    }

    // A draw is an explicit App action and can run in-chat. Browsing/searching
    // the sign catalogue remains a Page Tool; do not turn "open the catalogue"
    // into an unsolicited random draw.
    final isSanshanDrawRequest = RegExp(
      r'(?:抽签|摇签|求签|求一签|抽一签|求个签|抽个签|抽一支|抽一根)',
    ).hasMatch(userText);
    if (tool.id == 'sanshan_lingqian' &&
        HeadlessToolDispatcher.hasExecutor(tool.id) &&
        isSanshanDrawRequest) {
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: arguments ?? AssistantToolArguments(toolId: tool.id),
      );
      return;
    }

    final explicitlyOpenYunqiPage = RegExp(
      r'(?:打开|进入|跳转到|去到).{0,16}(?:五运六气|推算|页面|工具页|工具)',
    ).hasMatch(userText);
    if (tool.id == 'yunqi' &&
        HeadlessToolDispatcher.hasExecutor(tool.id) &&
        !explicitlyOpenYunqiPage) {
      // The registered YunQi date slot is optional and explicitly defaults to
      // the device-local calendar day. Resolve that App-owned default before
      // execution so the actual date is persisted with the result.
      // Only an explicit page-navigation request keeps the Page Tool path.
      final request = arguments ?? AssistantToolArguments(toolId: tool.id);
      final suppliedDate = request['date']?.trim();
      final now = DateTime.now();
      final currentDate = '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final executionArguments = AssistantToolArguments(
        toolId: tool.id,
        values: Map<String, String>.unmodifiable({
          ...request.values,
          if (suppliedDate == null || suppliedDate.isEmpty) 'date': currentDate,
        }),
      );
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: executionArguments,
      );
      return;
    }

    final hasExplicitHeadlessDate = arguments?.values.containsKey('date') == true;
    if (HeadlessToolDispatcher.hasExecutor(tool.id) && hasExplicitHeadlessDate) {
      await _executeHeadlessTool(
        userText,
        tool,
        mode: activeMode,
        traceContext: activeTraceContext,
        origin: origin,
        arguments: arguments,
      );
      return;
    }
    // Explicit open requests (typed "打开…" or selected from the tool menu)
    // perform the existing capability/argument validation above and open the
    // tool directly. No redundant assistant instruction or second confirmation
    // tap is generated.
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.toolExecution,
      status: AiTraceStatus.notStarted,
      toolId: tool.id,
      route: 'page_tool',
    );
    setState(() {
      _lastEffectiveMode = activeMode;
      _messages.add(_InterviewMessage(text: userText, isUser: true));
      _error = null;
    });
    _inputController.clear();
    _scrollToBottom();
    await _openTool(
      tool,
      mode: activeMode,
      arguments: arguments,
      traceContext: activeTraceContext,
      pendingUserText: userText,
      pendingOrigin: origin,
    );
  }

  Future<void> _restoreVisibleConversationToModel({
    required int conversationId,
  }) async {
    if (_status?.ready != true) return;
    final restore = LocalAiTranscriptRestorePolicy.fromMessages(
      _messages
          .where((message) => message.includeInModelContext)
          .map((message) => LocalAiTranscriptMessage(
                role: message.isUser
                    ? LocalAiTranscriptRole.user
                    : LocalAiTranscriptRole.assistant,
                text: message.text,
              ))
          .toList(growable: false),
    );
    final userInputProjection =
        LocalAiTranscriptRestorePolicy.projectUserMessages(
      _messages
          .where((message) => message.isUser)
          .map((message) => message.text),
    );
    await _service.restoreConversation(
      conversationId: conversationId,
      restore: restore,
      userMessages: userInputProjection.messages,
      userMessagesTruncated: userInputProjection.truncated,
    );
  }

  Future<void> _requestAssistantResultInterpretation({
    required String prompt,
    required AssistantMode mode,
    String? retrievalQuery,
    String? toolId,
    String? toolStatus,
    List<String> sourceIds = const [],
    AssistantToolResult? toolResult,
    List<ReasoningExecutionResult> executionResults = const [],
    bool showPromptInTimeline = true,
    bool allowWhileSending = false,
    bool restoreVisibleConversation = true,
  }) async {
    if ((_sending && !allowWhileSending) ||
        _modelControlBusy ||
        _structuredDiagnosisBusy) {
      return;
    }
    if (_status?.ready != true || _statusUnknown) {
      if (mounted) {
        setState(() => _error = '本地模型尚未就绪，无法生成结果解释；请先确认模型状态。');
      }
      return;
    }
    final normalizedPrompt = prompt.trim();
    if (normalizedPrompt.isEmpty) return;

    final traceContext = _traceRecorder.start(
      stage: AiTraceStage.input,
      route: 'result_interpretation',
      mode: mode.name,
    );
    if (!await _validateActiveContext(
      traceContext: traceContext,
      route: 'result_interpretation',
    )) {
      return;
    }
    final conversationGeneration = _historyRestoreGeneration;
    var inferenceCompleted = false;
    try {
      // Freeze one persisted session ID across restoration and inference. A
      // history switch during an await must not redirect the second operation.
      final conversationId = await _requireConversationId();
      if (!mounted || conversationGeneration != _historyRestoreGeneration) {
        return;
      }
      // Ensure the immediately preceding deterministic result is part of the
      // native model context before adding this explicit user-requested action.
      if (restoreVisibleConversation) {
        await _restoreVisibleConversationToModel(
          conversationId: conversationId,
        );
      }
      if (!mounted || conversationGeneration != _historyRestoreGeneration) {
        return;
      }
      setState(() {
        _lastEffectiveMode = mode;
        if (showPromptInTimeline) {
          _messages.add(_InterviewMessage(
            text: normalizedPrompt,
            isUser: true,
          ));
        }
        _sending = true;
        _error = null;
      });
      _scrollToBottom();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'result_interpretation',
        mode: mode.name,
        toolId: toolId,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: 'result_interpretation',
        mode: mode.name,
        toolId: toolId,
      );

      final effectiveExecutionResults = <ReasoningExecutionResult>[
        ...executionResults,
      ];
      if (effectiveExecutionResults.isEmpty && toolResult != null) {
        final invocationId =
            'tool-${traceContext.traceId ?? DateTime.now().toUtc().microsecondsSinceEpoch}';
        final projected = ToolResultReasoningProjection.tryProject(
          result: toolResult,
          invocationId: invocationId,
        );
        if (projected != null) effectiveExecutionResults.add(projected);
      }
      if (effectiveExecutionResults.isEmpty && toolResult != null) {
        // The UI offered interpretation only for a validated result, but the
        // structured projection failed. Never ask the model to explain a
        // result it did not receive; that path lets it claim the tool result
        // was missing or fabricate fields.
        if (mounted) {
          setState(() {
            _error = '工具结果缺少可验证的结构化输出或来源，无法生成解释；不会推测未返回字段。';
          });
        }
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: AiTraceStatus.failed,
          mode: mode.name,
          toolId: toolId,
          errorCode: 'TOOL_RESULT_PROJECTION_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
          mode: mode.name,
          toolId: toolId,
          errorCode: 'TOOL_RESULT_PROJECTION_FAILED',
        );
        return;
      }
      final response = await _sendTextWithKnowledgeContext(
        normalizedPrompt,
        conversationId: conversationId,
        mode: mode,
        traceContext: traceContext,
        retrievalQuery: retrievalQuery,
        executionResults: effectiveExecutionResults,
      );
      inferenceCompleted = response.nativeInferenceStatus == AiTraceStatus.succeeded;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: response.nativeInferenceStatus,
        mode: mode.name,
        toolId: toolId,
      );
      final mergedSourceIds = <String>{
        ...sourceIds,
        ...response.sourceIds,
      }.toList(growable: false);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.modelOutput,
        status: response.protocolValidated ? AiTraceStatus.succeeded : AiTraceStatus.failed,
        mode: mode.name,
        toolId: toolId,
        sourceIds: mergedSourceIds,
        errorCode: response.protocolFailureCode,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: response.protocolValidated ? AiTraceStatus.succeeded : AiTraceStatus.failed,
        mode: mode.name,
        toolId: toolId,
        sourceIds: mergedSourceIds,
        errorCode: response.protocolFailureCode,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(_InterviewMessage(
          text: response.text,
          isUser: false,
          sourceIds: response.sourceIds,
          onSourceTap: _openKnowledgeSource,
          knowledgeStatus: response.knowledgeStatus,
          contextBoundaryNotice: response.contextBoundaryNotice,
        ));
      });
      if (response.protocolValidated) {
        final persisted = await _persistSuccessfulTurn(
          userText: showPromptInTimeline ? normalizedPrompt : '',
          assistantText: response.text,
          mode: mode,
          toolId: toolId,
          toolStatus: toolStatus,
          sourceIds: mergedSourceIds,
          knowledgeStatus: response.knowledgeStatus,
          traceId: traceContext.traceId,
          reasoningRequestId: response.reasoningRequestId,
          historyBudgetState: response.persistedHistoryBudgetState,
          historyKeptTurns: response.persistedHistoryKeptTurns,
        );
  
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          mode: mode.name,
          toolId: toolId,
          sourceIds: mergedSourceIds,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
  
      } else {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: AiTraceStatus.notApplicable,
          mode: mode.name,
          toolId: toolId,
          errorCode: 'PROTOCOL_REJECTED_NO_SUCCESS_PERSISTENCE',
        );
      }
      if (mounted) _scrollToBottom();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        mode: mode.name,
        toolId: toolId,
        sourceIds: mergedSourceIds,
      );
    } catch (error) {
      final nativeCommitUnknown = error is PlatformException &&
          (error.code == 'REASONING_FINALIZE_ACK_UNKNOWN' ||
              error.code == 'REASONING_REJECT_ACK_UNKNOWN');
      if (mounted) {
        final readableFailure = error is PlatformException
            ? (localAiInputBudgetUserMessage(error) ??
                error.message ??
                error.code)
            : error.toString();
        setState(() {
          _error = nativeCommitUnknown
              ? 'Native 提交确认状态未知：本轮未自动重放，也未写入成功历史。'
                  '请先确认会话状态后再继续。'
              : 'AI 结果解释未完成：$readableFailure';
        });
      }
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: inferenceCompleted ? AiTraceStatus.succeeded : AiTraceStatus.unknown,
        mode: mode.name,
        toolId: toolId,
        errorCode: inferenceCompleted ? null : 'RESULT_INTERPRETATION_FAILED',
      );
      if (!inferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: AiTraceStatus.notStarted,
          mode: mode.name,
          toolId: toolId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: AiTraceStatus.notStarted,
          mode: mode.name,
          toolId: toolId,
          errorCode: 'RESULT_INTERPRETATION_NOT_PERSISTED',
        );
      }
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
        mode: mode.name,
        toolId: toolId,
        errorCode: 'RESULT_INTERPRETATION_FAILED',
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<Widget?> _resolveClassicKnowledgeDestination(
    ClassicHit hit,
  ) async {
    final asset = hit.asset?.trim();
    if (asset != null && asset.isNotEmpty) {
      final moduleId =
          ClassicSearchService.contextualModuleIdForSource(hit.source);
      return MarkdownDocScreen(
        title: hit.title,
        asset: asset,
        contextualAskModuleId: moduleId,
        contextualAskAnchorId:
            ClassicSearchService.contextualAnchorIdForHit(hit),
        contextualAskSourceId: moduleId == null ? null : asset,
        contextualAskParagraphs: moduleId != null,
      );
    }
    final bookId = hit.bookId;
    final chapterIndex = hit.chapterIndex;
    if (bookId == null || chapterIndex == null) return null;

    GujiBook? book;
    for (final candidate in kGujiBooks) {
      if (candidate.id == bookId) {
        book = candidate;
        break;
      }
    }
    if (book == null) return null;
    final chapter = await GujiRepository.chapterAtIndex(book, chapterIndex);
    if (chapter == null) return null;
    return GujiChapterScreen(book: book, chapter: chapter);
  }

  Future<void> _showAssistantToolInvocation(String invocationId) async {
    const hexCharacters = '0123456789abcdefABCDEF';
    if (invocationId.length != 32 ||
        invocationId.split('').any((character) => !hexCharacters.contains(character))) {
      throw ArgumentError('TOOL_INVOCATION_ID_INVALID');
    }
    final conversationId = await _requireConversationId();
    final result = await AssistantToolInvocationLedger(_conversationStore)
        .loadTerminalResult(
      conversationId: conversationId,
      invocationId: invocationId,
    );
    if (!mounted) return;
    if (result == null) {
      setState(() => _error = '当前会话中找不到这条 App 工具执行记录。');
      return;
    }
    await showFoldAwareDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('工具执行记录：${result.title}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('App 已记录的工具结果'),
                const SizedBox(height: 4),
                if (result.values.isEmpty)
                  const Text('没有可核验的结果字段；不展示未验证结果。')
                else
                  ...result.values.entries.map(
                    (entry) => Text('${entry.key}：${entry.value}'),
                  ),
                if (result.disclaimer?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Text(result.disclaimer!.trim()),
                ],
                if (result.status != AssistantToolExecutionStatus.succeeded) ...[
                  const SizedBox(height: 10),
                  const Text('此记录不是已验证的成功结果。系统不会自动重放本次动作。'),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openKnowledgeSource(String sourceId) async {
    final parts = sourceId.split(':');
    if (parts.isEmpty || !mounted) return;
    Widget? destination;
    try {
      switch (parts.first) {
        case 'assistant-tool-invocation':
          if (parts.length != 2) break;
          await _showAssistantToolInvocation(parts[1]);
          return;
        case 'formula':
          if (parts.length < 2) break;
          await FormulaRepository.load();
          final matches = FormulaRepository.getAll()
              .where((item) => item.id == parts.sublist(1).join(':'));
          if (matches.isNotEmpty) {
            destination = FormulaDetailScreen(formula: matches.first);
          }
          break;
        case 'herb':
          if (parts.length < 2) break;
          await HerbRepository.load();
          final name = parts.sublist(1).join(':');
          final matches = HerbRepository.getAll()
              .where((item) => item.name == name);
          if (matches.isNotEmpty) {
            destination = HerbDetailScreen(herb: matches.first);
          }
          break;
        case 'acupoint':
          if (parts.length < 2) break;
          await AcupointRepository.load();
          final name = parts.sublist(1).join(':');
          final matches = AcupointRepository.getAll()
              .where((item) => item.name == name);
          if (matches.isNotEmpty) {
            destination = AcupointDetailScreen(acupoint: matches.first);
          }
          break;
        case 'acupuncture':
          if (parts.length < 3) break;
          await AcupunctureRepository.load();
          final categoryId = parts[1];
          final entryId = int.tryParse(parts.sublist(2).join(':'));
          if (entryId == null) break;
          final categories = AcupunctureRepository.getAll();
          final categoryMatches =
              categories.where((category) => category.id == categoryId);
          if (categoryMatches.isEmpty) break;
          final entryMatches = categoryMatches.first.entries
              .where((entry) => entry.id == entryId);
          if (entryMatches.isEmpty) break;
          destination = Scaffold(
            appBar: AppBar(title: Text('针灸来源：${entryMatches.first.symptom}')),
            body: AcupunctureScreen(
              initialCategoryId: categoryId,
              initialEntryId: entryId,
            ),
          );
          break;
        case 'medical_case':
          if (parts.length < 2) break;
          final sequence = int.tryParse(parts.sublist(1).join(':'));
          if (sequence == null) break;
          final cases = await getAllMedicalCases();
          final matches = cases.where((item) => item.seq == sequence);
          if (matches.isNotEmpty) {
            destination = MedicalCaseDetailScreen(
              c: matches.first,
              allCases: cases,
            );
          }
          break;
        case 'neijing':
          // Classic lecture/text IDs resolve through the classic index first.
          // Structured Neijing entries resolve only by their exact entry ID.
          final classicHit =
              await ClassicSearchService.findBySourceId(sourceId);
          if (classicHit != null) {
            destination =
                await _resolveClassicKnowledgeDestination(classicHit);
          } else if (parts.length >= 2) {
            final entryId = parts.sublist(1).join(':');
            if (entryId.isNotEmpty) {
              destination = NeijingEntriesScreen(initialEntryId: entryId);
            }
          }
          break;
        case 'yijing-reading':
        case 'minggua-reading':
          final readerAsset =
              ClassicSearchService.findReaderAssetBySourceId(sourceId);
          if (readerAsset != null) {
            final anchorId =
                ClassicSearchService.contextualAnchorIdForReaderAsset(
              moduleId: readerAsset.moduleId,
              asset: readerAsset.asset,
            );
            if (anchorId != null) {
              destination = MarkdownDocScreen(
                title: readerAsset.title,
                asset: readerAsset.asset,
                contextualAskModuleId: readerAsset.moduleId,
                contextualAskAnchorId: anchorId,
                contextualAskSourceId: readerAsset.asset,
                contextualAskParagraphs: true,
              );
            }
          }
          break;
        case 'neijing-reading':
        case 'bencao':
        case 'bencao-reading':
        case 'shanghan':
        case 'jingui':
        case 'guji':
        case 'zhenjiu':
        case 'zhenjiu-reading':
          final hit = await ClassicSearchService.findBySourceId(sourceId);
          if (hit != null) {
            destination = await _resolveClassicKnowledgeDestination(hit);
          }
          break;
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '来源打开失败：$error');
      }
      return;
    }
    if (!mounted) return;
    if (destination == null) {
      setState(() => _error = '该来源 ID 无法解析到现有知识库条目：$sourceId');
      return;
    }
    await Navigator.push<void>(
      context,
      FoldAwareMaterialPageRoute(
        sourceContext: context,
        builder: (_) => destination!,
      ),
    );
  }

  Future<void> _openTool(
    AssistantToolDefinition tool, {
    required AssistantMode mode,
    AssistantToolArguments? arguments,
    AiTraceContext? traceContext,
    bool pageOwnsInput = false,
    String? pendingUserText,
    InvocationOrigin? pendingOrigin,
  }) async {
    final activeTraceContext =
        traceContext ?? const AiTraceContext.disabled();
    if (pendingOrigin != null) {
      _pendingToolOrigin = pendingOrigin;
    }
    if (tool.id == 'structured_diagnosis') {
      await _startInlineTcmInterview(
        initialUserMessage: '继续规则辨证',
        traceContext: traceContext,
      );
      return;
    }
    final toolConversationGeneration = _historyRestoreGeneration;
    final toolConversationFuture = _conversationIdFuture;
    // Every execution path (including quick actions with no extracted args)
    // must pass the same contract. Otherwise required parameters can be
    // bypassed simply by opening a tool from a shortcut.
    final toolArguments =
        arguments ?? AssistantToolArguments(toolId: tool.id);
    final navigationIntent = AssistantToolRouter.navigationIntent(
      tool: tool,
      arguments: toolArguments,
      pageOwnsInput: pageOwnsInput,
    );
    final routeArguments = AssistantToolArguments(
      toolId: navigationIntent.toolId,
      values: navigationIntent.arguments,
    );
    if (!navigationIntent.pageOwnsInput) {
      final errors = toolArguments.validateAgainst(tool);
      if (errors.isNotEmpty) {
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.argumentValidation,
          status: AiTraceStatus.failed,
          toolId: tool.id,
          errorCode: 'INVALID_ARGUMENTS',
        );
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.toolExecution,
          status: AiTraceStatus.notStarted,
          toolId: tool.id,
          errorCode: 'ARGUMENT_VALIDATION_FAILED',
        );
        if (mounted) {
          setState(() => _error = '工具参数未通过校验：${errors.join('；')}');
        }
        await _traceRecorder.record(
          activeTraceContext,
          stage: AiTraceStage.finalRender,
          status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
          toolId: tool.id,
          errorCode: 'INVALID_ARGUMENTS',
        );
        return;
      }
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.argumentValidation,
        status: AiTraceStatus.succeeded,
        toolId: tool.id,
      );
    } else {
      // Time/random Meihua methods collect their own inputs in the legacy
      // page. Headless number parameters must not block this separate method.
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.argumentValidation,
        status: AiTraceStatus.notApplicable,
        toolId: tool.id,
        errorCode: 'PAGE_OWNS_METHOD_INPUT',
      );
    }
    if (_toolRouteActive) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.toolExecution,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'TOOL_ROUTE_ALREADY_ACTIVE',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: tool.id,
        errorCode: 'TOOL_ROUTE_ALREADY_ACTIVE',
      );
      return;
    }
    _toolRouteActive = true;
    _pendingToolSelection = false;
    _pendingBaziArguments = null;
    _pendingZiweiArguments = null;
    _pendingMeihuaArguments = null;
    Object? result;
    try {
      result = await Navigator.push<Object?>(

        context,
        FoldAwareMaterialPageRoute(
          sourceContext: context,
          builder: (_) => _AssistantToolRouteGuard(
            cancellationResult: AssistantToolResult(
              toolId: tool.id,
              title: tool.title,
              values: const {},
              status: AssistantToolExecutionStatus.cancelled,
              disclaimer: '用户退出工具页面，未提交执行结果。',
            ),
            child: widget.testToolRouteBuilder?.call(tool, routeArguments) ??
                (tool.builderWithArguments != null
                    ? tool.builderWithArguments!(routeArguments)
                    : tool.builder()),
          ),
        ),
      );
    } catch (error) {
      result = AssistantToolResult(
        toolId: tool.id,
        title: tool.title,
        status: AssistantToolExecutionStatus.failed,
        values: const {'错误': 'MISSING'},
        disclaimer: '工具页面执行异常：$error',
      );
    } finally {
      _toolRouteActive = false;
    }
    if (!mounted) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.toolExecution,
        status: AiTraceStatus.unknown,
        toolId: tool.id,
        errorCode: 'PAGE_RESULT_RECEIVED_AFTER_DISPOSE',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.notApplicable,
        toolId: tool.id,
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'SCREEN_DISPOSED',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.notApplicable,
        toolId: tool.id,
      );
      return;
    }
    final presentation = HeadlessToolResultHandler.handlePage(
      toolId: tool.id,
      toolTitle: tool.title,
      rawResult: result,
      expectedArguments: toolArguments.values,
      aiReady: _status?.ready == true && !_statusUnknown,
      pageOwnsInput: pageOwnsInput,
    );
    final normalizedResult = presentation.result;
    if (presentation.resultContractErrors.isNotEmpty) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.toolExecution,
        status: AiTraceStatus.unknown,
        toolId: tool.id,
        errorCode: 'PAGE_TOOL_RESULT_INVALID',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.failed,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      setState(() => _error = '工具返回结果未通过契约校验：' +
          presentation.resultContractErrors.join('；'));
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: tool.id,
        errorCode: 'RESULT_CONTRACT_INVALID',
      );
      return;
    }

    final executionStatus = switch (normalizedResult.status) {
      AssistantToolExecutionStatus.succeeded => AiTraceStatus.succeeded,
      AssistantToolExecutionStatus.noResult => AiTraceStatus.unknown,
      AssistantToolExecutionStatus.failed => AiTraceStatus.failed,
      AssistantToolExecutionStatus.cancelled => AiTraceStatus.notStarted,
      AssistantToolExecutionStatus.unknown => AiTraceStatus.unknown,
    };
    // Fail-closed for page-owned results as well: only a validated SUCCEEDED
    // result may carry sourceIds into the timeline, persistence or trace.
    final displaySourceIds =
        normalizedResult.status == AssistantToolExecutionStatus.succeeded
            ? normalizedResult.sourceIds
            : const <String>[];
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.toolExecution,
      status: executionStatus,
      toolId: tool.id,
      sourceIds: displaySourceIds,
    );
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.businessExecution,
      status: executionStatus,
      toolId: tool.id,
      sourceIds: displaySourceIds,
    );

    if (presentation.argumentErrors.isNotEmpty) {
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.failed,
        toolId: tool.id,
        errorCode: 'RESULT_ARGUMENTS_MISMATCH',
      );
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.persistence,
        status: AiTraceStatus.notStarted,
        toolId: tool.id,
        errorCode: 'RESULT_ARGUMENTS_MISMATCH',
      );
      setState(() => _error = '工具返回参数未通过契约校验：' +
          presentation.argumentErrors.join('；'));
      await _traceRecorder.record(
        activeTraceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: tool.id,
        errorCode: 'RESULT_ARGUMENTS_MISMATCH',
      );
      return;
    }
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.resultValidation,
      status: AiTraceStatus.succeeded,
      toolId: tool.id,
      sourceIds: displaySourceIds,
    );
    final resultText = normalizedResult.toUserVisibleText();
    final response = presentation.responseText;
    final canRetry = presentation.canRetry;
    final canInterpret = presentation.canInterpret;
    final autoInterpret = presentation.autoInterpret;
    final needsTcmKnowledge = _needsTcmKnowledgeForTool(mode, tool.id);
    final interpretationPrompt = presentation.interpretationPrompt;
    setState(() {
      _messages.add(_InterviewMessage(
        text: response,
        isUser: false,
        sourceIds: displaySourceIds,
        // The actual result is projected into the reasoning request as
        // executionResults; the UI text must not be replayed as a hidden
        // duplicate model-context message.
        includeInModelContext: false,
        actionLabel: canRetry
            ? '重试${tool.title}'
            : canInterpret && !autoInterpret
                ? 'AI总结解读'
                : null,
        onAction: canRetry
            ? () => unawaited(_openTool(
                  tool,
                  mode: mode,
                  arguments: toolArguments,
                  traceContext: activeTraceContext,
                ))
            : canInterpret && !autoInterpret
                ? () => unawaited(_requestAssistantResultInterpretation(
                      prompt: interpretationPrompt,
                      mode: mode,
                      retrievalQuery: needsTcmKnowledge
                          ? '${tool.title} $resultText'
                          : null,
                      toolId: tool.id,
                      toolStatus: normalizedResult.statusLabel,
                      sourceIds: displaySourceIds,
                      toolResult: normalizedResult,
                    ))
                : null,
      ));
    });
    int? conversationId;
    var persistenceStarted = false;
    var persistenceStatus = AiTraceStatus.notStarted;
    String? persistenceErrorCode;
    try {
      conversationId = await toolConversationFuture;
      if (conversationId != null) {
        persistenceStarted = true;
        final origin = pendingOrigin ?? _pendingToolOrigin;
        if (pendingUserText != null && pendingUserText.trim().isNotEmpty) {
          await _conversationStore.saveAssistantMessage(
            conversationId: conversationId,
            role: 'user',
            content: pendingUserText,
            metadata: AssistantMessageMetadata(
              mode: mode.name,
              selectedMode: _assistantMode.name,
              replayable: true,
              traceId: activeTraceContext.traceId,
              invocationOrigin: origin?.name,
              contextRef: _activeContextRef,
            ).encode(),
          );
        }
        await _conversationStore.saveAssistantMessage(
          conversationId: conversationId,
          role: 'assistant',
          content: response,
          metadata: AssistantMessageMetadata(
            mode: mode.name,
            selectedMode: _assistantMode.name,
            replayable: false,
            toolId: tool.id,
            toolStatus: normalizedResult.statusLabel,
            sourceIds: displaySourceIds,
            toolArguments: normalizedResult.arguments,
            traceId: activeTraceContext.traceId,
            invocationOrigin: origin?.name,
            contextRef: _activeContextRef,
          ).encode(),
        );
        persistenceStatus = AiTraceStatus.succeeded;
      } else {
        persistenceErrorCode = 'CONVERSATION_UNAVAILABLE';
      }
    } catch (error) {
      persistenceStatus = persistenceStarted
          ? AiTraceStatus.unknown
          : AiTraceStatus.notStarted;
      persistenceErrorCode = persistenceStarted
          ? 'TOOL_RESULT_PERSISTENCE_UNKNOWN'
          : 'CONVERSATION_UNAVAILABLE';
      debugPrint('[AssistantHistory] 保存工具结果失败：$error');
    }
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.persistence,
      status: persistenceStatus,
      conversationId: conversationId,
      toolId: tool.id,
      sourceIds: displaySourceIds,
      errorCode: persistenceErrorCode,
    );
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.persistedState,
      status: persistenceStatus,
      conversationId: conversationId,
      toolId: tool.id,
      sourceIds: displaySourceIds,
      errorCode: persistenceErrorCode,
    );
    String? finalRenderErrorCode;
    try {
      // Automatic interpretation restores the same verified result in its
      // own traced call. Other result states still synchronize the normal context.
      if (!autoInterpret &&
          conversationId != null &&
          toolConversationGeneration == _historyRestoreGeneration) {
        await _restoreVisibleConversationToModel(
          conversationId: conversationId,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = '工具结果已加入对话记录，但同步到本地模型上下文失败：$error';
        });
      }
      finalRenderErrorCode = 'MODEL_CONTEXT_RESTORE_FAILED';
    }
    if (mounted) _scrollToBottom();
    await _traceRecorder.record(
      activeTraceContext,
      stage: AiTraceStage.finalRender,
      status: mounted ? AiTraceStatus.succeeded : AiTraceStatus.notApplicable,
      conversationId: conversationId,
      toolId: tool.id,
      sourceIds: displaySourceIds,
      errorCode: finalRenderErrorCode,
    );
    if (autoInterpret &&
        mounted &&
        conversationId != null &&
        toolConversationGeneration == _historyRestoreGeneration) {
      await _requestAssistantResultInterpretation(
        prompt: interpretationPrompt,
        mode: mode,
        retrievalQuery: needsTcmKnowledge
            ? _tcmToolKnowledgeQueryForResult('', tool)
            : null,
        toolId: tool.id,
        toolStatus: normalizedResult.statusLabel,
        sourceIds: displaySourceIds,
        toolResult: normalizedResult,
        showPromptInTimeline: false,
        allowWhileSending: true,
      );
    }

    // A validated result remains useful in the current timeline even when its
    // SQLite write is unavailable. Do not silently equate that with history
    // persistence, and never re-run a tool whose write outcome is unknown.
    if (mounted && persistenceStatus != AiTraceStatus.succeeded) {
      final existingError = _error?.trim();
      final persistenceWarning = switch (persistenceErrorCode) {
        'CONVERSATION_UNAVAILABLE' =>
          '工具结果已在当前对话显示，但当前会话不可用，未能写入历史记录。离开前请先复制结果。',
        'TOOL_RESULT_PERSISTENCE_UNKNOWN' =>
          '工具结果已在当前对话显示，但历史保存状态未知。为避免可能重复执行工具，本次未自动重跑；请先复制结果并核对历史记录。',
        _ =>
          '工具结果已在当前对话显示，但历史保存未确认（${persistenceErrorCode ?? 'UNKNOWN'}）。请先复制结果并核对历史记录。',
      };
      setState(() {
        _error = [
          if (existingError != null && existingError.isNotEmpty) existingError,
          persistenceWarning,
        ].join('\n\n');
      });
    }
  }

  void _resetModeTransientState() {
    // Switching role abandons every pending quick action from the previous
    // mode: rebuild bubbles without option chips and drop any active interview
    // controller so the next request cannot be hijacked by the old role.
    for (var index = 0; index < _messages.length; index++) {
      final message = _messages[index];
      if (message.options.isEmpty && message.onOptionSelected == null) continue;
      _messages[index] = _InterviewMessage(
        text: message.text,
        isUser: message.isUser,
        includeInModelContext: message.includeInModelContext,
        actionLabel: message.actionLabel,
        onAction: message.onAction,
        sourceIds: message.sourceIds,
        onSourceTap: message.onSourceTap,
        knowledgeStatus: message.knowledgeStatus,
        contextBoundaryNotice: message.contextBoundaryNotice,
        diagnosisResult: message.diagnosisResult,
        onBookmark: message.onBookmark,
        onShare: message.onShare,
        onCopyPrescription: message.onCopyPrescription,
      );
    }
    _tcmInterviewController = null;
    _pendingToolSelection = false;
    _pendingToolOrigin = null;
    _pendingBaziArguments = null;
    _pendingZiweiArguments = null;
    _pendingMeihuaArguments = null;
    _pendingChengguArguments = null;
    _pendingHuangdiSijiArguments = null;
    _pendingXiaoliurenArguments = null;
    _pendingYiJingArguments = null;
    _pendingDosageArguments = null;
    _pendingZiWuArguments = null;
    _pendingDreamArguments = null;
    _pendingShoushengDebtArguments = null;
    _pendingSavedChartsArguments = null;
    _pendingGuanshaArguments = null;
    _confirmedDraft = null;
    _contextResolutionError = null;
    _error = null;
  }

  Widget _buildModeSelector(BuildContext context) {
    final tools = AssistantToolRouter.quickActions(_assistantMode);
    final busy = _sending || _modelControlBusy || _structuredDiagnosisBusy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, 0),
      child: Wrap(
        key: const ValueKey('assistant-mode-selector'),
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          PopupMenuButton<AssistantMode>(
            tooltip: '切换助手角色',
            enabled: !busy,
            onSelected: (mode) => setState(() {
              _assistantMode = mode;
              if (mode != AssistantMode.automatic) {
                _lastEffectiveMode = mode;
              }
              _resetModeTransientState();
            }),
            itemBuilder: (context) => [
              for (final mode in AssistantMode.values)
                PopupMenuItem<AssistantMode>(
                  value: mode,
                  child: Text(mode.label),
                ),
            ],
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, size: 16),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      _assistantMode.label,
                      style: const TextStyle(
                        fontSize: AppType.caption,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    const Icon(Icons.expand_more, size: 17),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<AssistantToolDefinition>(
            tooltip: '调用 App 工具',
            enabled: !busy && tools.isNotEmpty,
            onSelected: (tool) => _requestTool(
              '打开${tool.title}',
              tool,
              origin: InvocationOrigin.userManual,
            ),
            itemBuilder: (context) => [
              for (final tool in tools)
                PopupMenuItem<AssistantToolDefinition>(
                  value: tool,
                  child: Text(tool.title),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.apps_outlined, size: 18),
                  SizedBox(width: AppSpacing.xs),
                  Text('入口', style: TextStyle(fontSize: AppType.caption)),
                  Icon(Icons.expand_more, size: 17),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }



  Future<void> _openHistory() async {
    final selectedId = await Navigator.push<int>(
      context,
      FoldAwareMaterialPageRoute(
        sourceContext: context,
        builder: (_) => AssistantHistoryScreen(
          loadConversations: _conversationStore.getAssistantConversations,
          deleteConversations: _conversationStore.deleteAssistantConversations,
        ),
      ),
    );
    if (!mounted || selectedId == null) return;
    await _restoreConversationById(selectedId);
  }

  Future<int?> _initializeContextualConversation() async {
    final expected = AiContextRef.normalizeMetadata(widget.contextRef);
    if (_contextRefInvalid) {
      if (mounted) {
        setState(() {
          _contextualInitializationPending = false;
          _inputController.clear();
          _contextResolutionError = '当前情境引用无效或含有未知字段；未恢复或提交上下文。';
        });
      }
      return null;
    }
    if (expected.isEmpty) {
      if (mounted) {
        setState(() => _contextualInitializationPending = false);
      }
      return _createNewConversation();
    }
    final authorization =
        await _contextResolutionGateway.validateMetadata(expected);
    if (!authorization.isReferenceValid) {
      if (mounted) {
        setState(() {
          _contextualInitializationPending = false;
          _inputController.clear();
          _contextResolutionError = _contextResolutionMessage(authorization.status);
        });
      }
      return null;
    }
    try {
      final conversations = await _conversationStore.getAssistantConversations(
        limit: 500,
      );
      for (final conversation in conversations) {
        final id = conversation['id'];
        if (id is! int) continue;
        final rows = await _conversationStore.getAssistantMessages(
          conversationId: id,
        );
        final persistedRefs = <Map<String, String>>[];
        var hasTranscript = false;
        for (final row in rows) {
          final role = row['role'] as String? ?? '';
          if (role != 'user' && role != 'assistant') continue;
          final messageContent = row['content'] as String? ?? '';
          if (messageContent.isEmpty) continue;
          hasTranscript = true;
          final metadata = AssistantMessageMetadata.decode(
            row['metadata'] as String? ?? '',
          );
          final storedRef = AiContextRef.normalizeMetadata(metadata.contextRef);
          if (storedRef.isEmpty) {
            persistedRefs.clear();
            break;
          }
          persistedRefs.add(storedRef);
        }
        if (!hasTranscript || persistedRefs.isEmpty) continue;
        if (!persistedRefs.every(
          (stored) => AiContextRef.matchesSameAnchor(stored, expected),
        )) {
          continue;
        }

        // Reuse only when every persisted turn carries this exact anchor,
        // including the passage/result version and snapshot identity.
        await _restoreConversationById(id, preserveContextPrompt: true);
        if (mounted) {
          setState(() => _contextualInitializationPending = false);
        }
        return id;
      }
      final created = await _createNewConversation();
      if (mounted) {
        setState(() => _contextualInitializationPending = false);
      }
      return created;
    } catch (error) {
      // Failure to inspect old history must not bind a different context. It is
      // safe to start a fresh conversation with the requested immutable ref.
      final created = await _createNewConversation();
      if (mounted) {
        setState(() {
          _contextualInitializationPending = false;
          _error = '无法检查当前情境的历史会话：$error。已新建独立会话，不会接入其他上下文。';
        });
      }
      return created;
    }
  }

  Future<void> _restoreConversationById(
    int selectedId, {
    bool preserveContextPrompt = false,
  }) async {
    final generation = ++_historyRestoreGeneration;
    var reasoningRecoveryFailed = false;
    try {
      await AssistantReasoningTurnLedger(_conversationStore)
          .recoverAndReconcile(conversationId: selectedId);
    } catch (error, stack) {
      reasoningRecoveryFailed = true;
      debugPrint('[AssistantHistory] Native 推理请求状态恢复失败：$error\n$stack');
    }
    final rows = await _conversationStore.getAssistantMessages(
      conversationId: selectedId,
    );
    if (!mounted || generation != _historyRestoreGeneration) return;
    TcmInterviewTaskState? taskState;
    try {
      taskState = await _conversationStore.getTcmInterviewTaskState(
        conversationId: selectedId,
      );
    } catch (error, stack) {
      debugPrint('[AssistantHistory] 结构化问诊状态读取失败：$error\n$stack');
    }
    if (!mounted || generation != _historyRestoreGeneration) return;
    final replayableUserMessages = LocalAiUserMessageRestoreProjectionBuilder();
    final restoredMessages = <_InterviewMessage>[];
    var restoredMode = _assistantMode;
    var restoredEffectiveMode = _lastEffectiveMode;
    var restoredPendingToolSelection = false;
    InvocationOrigin? restoredPendingToolOrigin;
    AssistantToolArguments? restoredPendingBaziArguments;
    AssistantToolArguments? restoredPendingGuanshaArguments;
    AssistantToolArguments? restoredPendingZiweiArguments;
    AssistantToolArguments? restoredPendingMeihuaArguments;
    AssistantToolArguments? restoredPendingChengguArguments;
    AssistantToolArguments? restoredPendingHuangdiSijiArguments;
    AssistantToolArguments? restoredPendingXiaoliurenArguments;
    AssistantToolArguments? restoredPendingYiJingArguments;
    AssistantToolArguments? restoredPendingDosageArguments;
    AssistantToolArguments? restoredPendingZiWuArguments;
    AssistantToolArguments? restoredPendingDreamArguments;
    AssistantToolArguments? restoredPendingShoushengDebtArguments;
    AssistantToolArguments? restoredPendingSavedChartsArguments;
    var restoredContextRef = const <String, String>{};
    var hasPersistedContextRef = false;
    var invalidPersistedContextRef = false;
    for (final row in rows) {
      final role = row['role'] as String? ?? '';
      final content = row['content'] as String? ?? '';
      final metadata = row['metadata'] as String? ?? '';
      if (content.isEmpty || (role != 'user' && role != 'assistant')) continue;
      final messageMetadata = AssistantMessageMetadata.decode(metadata);
      if (messageMetadata.contextRef.isNotEmpty) {
        hasPersistedContextRef = true;
        final typedReference =
            AiContextRef.fromMetadata(messageMetadata.contextRef);
        if (typedReference == null) {
          invalidPersistedContextRef = true;
        } else {
          restoredContextRef = typedReference.toMetadata();
        }
      }
      final selectedModeValue = messageMetadata.selectedMode;
      final effectiveModeValue = messageMetadata.mode;
      final legacyModeValue = selectedModeValue == null ? effectiveModeValue : null;
      AssistantMode? messageEffectiveMode;
      for (final mode in AssistantMode.values) {
        if (mode.name == selectedModeValue || mode.name == legacyModeValue) {
          restoredMode = mode;
        }
        if (mode.name == effectiveModeValue && mode != AssistantMode.automatic) {
          restoredEffectiveMode = mode;
          messageEffectiveMode = mode;
        }
      }
      final isUser = role == 'user';
      if (isUser) {
        restoredPendingToolSelection = false;
        restoredPendingToolOrigin = null;
        restoredPendingBaziArguments = null;
        restoredPendingGuanshaArguments = null;
        restoredPendingZiweiArguments = null;
        restoredPendingMeihuaArguments = null;
        restoredPendingChengguArguments = null;
        restoredPendingHuangdiSijiArguments = null;
        restoredPendingXiaoliurenArguments = null;
        restoredPendingYiJingArguments = null;
        restoredPendingDosageArguments = null;
        restoredPendingZiWuArguments = null;
        restoredPendingDreamArguments = null;
        restoredPendingShoushengDebtArguments = null;
        restoredPendingSavedChartsArguments = null;
      } else {
        restoredPendingToolSelection = messageMetadata.toolChoicePending;
        restoredPendingToolOrigin = null;
        if (messageMetadata.toolChoicePending ||
            messageMetadata.toolStatus == 'AWAITING_PARAMETERS') {
          for (final candidate in InvocationOrigin.values) {
            if (candidate.name == messageMetadata.invocationOrigin) {
              restoredPendingToolOrigin = candidate;
              break;
            }
          }
        }
      }
      final pendingToolId = isUser ? null : messageMetadata.toolId;
      final pendingTool = pendingToolId == null
          ? null
          : AssistantToolRouter.byId(pendingToolId);
      final actionMode = messageEffectiveMode ?? restoredEffectiveMode;
      final completedToolStatus = messageMetadata.toolStatus;
      final retryFailedTool = pendingTool != null &&
          completedToolStatus == AssistantToolExecutionStatus.failed.name.toUpperCase();
      final openPendingTool = pendingTool != null && completedToolStatus == null;
      final restoredToolArguments = pendingTool == null
          ? null
          : AssistantToolArguments(
              toolId: pendingTool.id,
              values: messageMetadata.toolArguments,
            );
      if (!isUser && pendingToolId == 'bazi') {
        restoredPendingBaziArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'guansha') {
        restoredPendingGuanshaArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'ziwei') {
        restoredPendingZiweiArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'meihua') {
        restoredPendingMeihuaArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'chenggu') {
        restoredPendingChengguArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'huangdi_siji') {
        restoredPendingHuangdiSijiArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'xiaoliuren') {
        restoredPendingXiaoliurenArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'yijing') {
        restoredPendingYiJingArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'dosage') {
        restoredPendingDosageArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'ziwu_liuzhu') {
        restoredPendingZiWuArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'dream') {
        restoredPendingDreamArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'shousheng_debt') {
        restoredPendingShoushengDebtArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      if (!isUser && pendingToolId == 'saved_charts') {
        restoredPendingSavedChartsArguments =
            completedToolStatus == 'AWAITING_PARAMETERS'
                ? restoredToolArguments
                : null;
      }
      final resolvedActionMode = actionMode ??
          (pendingTool?.modes.contains(AssistantMode.metaphysics) == true
              ? AssistantMode.metaphysics
              : pendingTool?.modes.contains(AssistantMode.tools) == true
                  ? AssistantMode.tools
                  : AssistantMode.consultation);
      final restoredTraceId = messageMetadata.traceId?.trim();
      final restoredTraceContext =
          restoredTraceId == null || restoredTraceId.isEmpty
              ? const AiTraceContext.disabled()
              : AiTraceContext.enabled(
                  traceId: restoredTraceId,
                  startedAt: DateTime.now(),
                );
      // Historical UNKNOWN tool output (including older synthetic page-route
      // IDs) remains visible to the user but is not replayed into model context.
      final hasTerminalToolOutcome = messageMetadata.toolStatus != null &&
          messageMetadata.toolStatus != 'AWAITING_PARAMETERS';
      final hasVerifiedToolResult =
          messageMetadata.toolStatus ==
                  AssistantToolExecutionStatus.succeeded.name.toUpperCase() &&
              messageMetadata.sourceIds.isNotEmpty &&
              !messageMetadata.sourceIds
                  .any((id) => id.startsWith('local-page-tool:'));
      // Ordinary assistant prose and parameter-clarification messages are
      // replayed. Terminal tool outcomes are replayed only when their persisted
      // status and source IDs prove a validated success.
      final includeInModelContext = messageMetadata.replayable &&
          (isUser || !hasTerminalToolOutcome || hasVerifiedToolResult);
      restoredMessages.add(_InterviewMessage(
        text: content,
        isUser: isUser,
        includeInModelContext: includeInModelContext,
        sourceIds: isUser ? const [] : messageMetadata.sourceIds,
        onSourceTap: _openKnowledgeSource,
        knowledgeStatus: isUser ? null : messageMetadata.knowledgeStatus,
        contextBoundaryNotice: isUser
            ? null
            : localAiHistoryBudgetNotice(
                state: LocalAiHistoryBudgetState.fromWire(
                  messageMetadata.historyBudgetState,
                ),
                keptTurns: messageMetadata.historyKeptTurns,
              ),
        actionLabel: retryFailedTool
            ? '重试${pendingTool.title}'
            : openPendingTool
                ? '打开${pendingTool.title}'
                : null,
        onAction: pendingTool == null
            ? null
            : retryFailedTool || openPendingTool
                ? () => _openTool(
                      pendingTool,
                      mode: resolvedActionMode,
                      arguments: restoredToolArguments,
                      traceContext: restoredTraceContext,
                    )
                : null,
      ));
      if (isUser && messageMetadata.replayable) {
        final attachmentNote = content.indexOf('（另附');
        replayableUserMessages.add(
          attachmentNote > 0 ? content.substring(0, attachmentNote) : content,
        );
      }
    }
    final resumableTask = taskState;
    _tcmInterviewController = null;
    if (resumableTask != null && resumableTask.transcript.isNotEmpty) {
      final lastTaskMessage = resumableTask.transcript.last;
      final taskTranscriptAlreadyVisible = restoredMessages.any(
        (message) =>
            message.isUser == lastTaskMessage.isUser &&
            message.text == lastTaskMessage.text,
      );
      if (!taskTranscriptAlreadyVisible) {
        for (final taskMessage in resumableTask.transcript) {
          restoredMessages.add(_InterviewMessage(
            text: taskMessage.text,
            isUser: taskMessage.isUser,
          ));
          if (taskMessage.isUser) replayableUserMessages.add(taskMessage.text);
        }
      }
      if (resumableTask.status == 'in_progress' &&
          resumableTask.pendingPromptId != null &&
          resumableTask.pendingPromptText != null &&
          resumableTask.pendingOptions.isNotEmpty) {
        _tcmInterviewController = TcmInterviewConversationController.restore(
          resumableTask,
          defaultGender: SettingsRepository.instance.defaultGender,
        );
        var promptIndex = -1;
        for (var index = restoredMessages.length - 1; index >= 0; index--) {
          final message = restoredMessages[index];
          if (!message.isUser &&
              message.text == resumableTask.pendingPromptText) {
            promptIndex = index;
            break;
          }
        }
        final prompt = _InterviewMessage(
          text: resumableTask.pendingPromptText!,
          isUser: false,
          options: resumableTask.pendingOptions,
          onOptionSelected: _handleTcmInterviewOption,
        );
        if (promptIndex >= 0) {
          restoredMessages[promptIndex] = prompt;
        } else {
          restoredMessages.add(prompt);
        }
      } else if (resumableTask.status == 'completed' &&
          resumableTask.completedDiagnosis != null) {
        _tcmInterviewController = TcmInterviewConversationController.restore(
          resumableTask,
          defaultGender: SettingsRepository.instance.defaultGender,
        );
        _persistedDiagnosisTaskIds.add(resumableTask.taskId);
        TcmInterviewTaskMessage? resultEntry;
        for (final entry in resumableTask.transcript.reversed) {
          if (entry.isResult) {
            resultEntry = entry;
            break;
          }
        }
        if (resultEntry != null) {
          final resultIndex = restoredMessages.lastIndexWhere(
            (message) => !message.isUser && message.text == resultEntry!.text,
          );
          final resultMessage = _diagnosisActionMessage(
            resultEntry.text,
            resumableTask.completedDiagnosis!,
          );
          if (resultIndex >= 0) {
            restoredMessages[resultIndex] = resultMessage;
          } else {
            restoredMessages.add(resultMessage);
          }
        }
      }
    }
    final hasRestoredPendingToolArguments = [
      restoredPendingBaziArguments,
      restoredPendingGuanshaArguments,
      restoredPendingZiweiArguments,
      restoredPendingMeihuaArguments,
      restoredPendingChengguArguments,
      restoredPendingHuangdiSijiArguments,
      restoredPendingXiaoliurenArguments,
      restoredPendingYiJingArguments,
      restoredPendingDosageArguments,
      restoredPendingZiWuArguments,
      restoredPendingDreamArguments,
      restoredPendingShoushengDebtArguments,
      restoredPendingSavedChartsArguments,
    ].any((arguments) => arguments != null);
    if ((restoredPendingToolSelection || hasRestoredPendingToolArguments) &&
        restoredPendingToolOrigin == null) {
      // Historical pending requests without a recorded origin cannot be
      // reclassified as manual or AI-origin. Keep history, but do not resume.
      restoredPendingToolSelection = false;
      restoredPendingBaziArguments = null;
      restoredPendingGuanshaArguments = null;
      restoredPendingZiweiArguments = null;
      restoredPendingMeihuaArguments = null;
      restoredPendingChengguArguments = null;
      restoredPendingHuangdiSijiArguments = null;
      restoredPendingXiaoliurenArguments = null;
      restoredPendingYiJingArguments = null;
      restoredPendingDosageArguments = null;
      restoredPendingZiWuArguments = null;
      restoredPendingDreamArguments = null;
      restoredPendingShoushengDebtArguments = null;
      restoredPendingSavedChartsArguments = null;
      const missingOriginMessage =
          '历史待续工具任务缺少明确的执行来源记录，已停止自动续跑。'
          '历史消息仍保留；请从工具页重新发起该操作。';
      restoredMessages.add(_InterviewMessage(
        text: missingOriginMessage,
        isUser: false,
      ));
      restoredPendingToolOrigin = null;
    }
    if (restoredMessages.isEmpty) return;

    final requestedContextRef = AiContextRef.normalizeMetadata(widget.contextRef);
    final contextMetadataValid = !invalidPersistedContextRef &&
        (!hasPersistedContextRef || restoredContextRef.isNotEmpty);
    final contextAnchorMatches = contextMetadataValid &&
        (requestedContextRef.isEmpty
            ? true
            : restoredContextRef.isNotEmpty &&
                AiContextRef.matchesSameAnchor(
                  restoredContextRef,
                  requestedContextRef,
                ));
    final authorizationTarget = requestedContextRef.isNotEmpty
        ? requestedContextRef
        : restoredContextRef;
    // Page entrypoints already resolved the source before opening this
    // conversation. History restoration validates the persisted anchor and
    // does not re-run a resolver against a transient tool-result snapshot.
    final restoredContextAuthorization =
        !contextAnchorMatches || authorizationTarget.isEmpty
            ? null
            : await _contextResolutionGateway.validateMetadata(
                authorizationTarget,
              );
    final canRestoreContext = contextAnchorMatches &&
        (authorizationTarget.isEmpty ||
            restoredContextAuthorization?.isReferenceValid == true);
    final contextRestoreError = !contextMetadataValid
        ? '历史会话的情境引用无效或不完整；未恢复模型上下文。'
        : !contextAnchorMatches
            ? '历史会话的情境锚点与当前页面不一致；未把历史上下文提交给模型。'
            : !canRestoreContext
                ? _contextResolutionMessage(
                    restoredContextAuthorization!.status,
                  )
                : null;

    final restore = LocalAiTranscriptRestorePolicy.fromMessages(
      restoredMessages
          .where((message) => message.includeInModelContext)
          .map((message) => LocalAiTranscriptMessage(
                role: message.isUser
                    ? LocalAiTranscriptRole.user
                    : LocalAiTranscriptRole.assistant,
                text: message.text,
              ))
          .toList(growable: false),
    );
    final replayableUserInputProjection = replayableUserMessages.build();
    setState(() {
      _conversationIdFuture = Future<int?>.value(selectedId);
      _assistantMode = restoredMode;
      _activeContextRef = Map.unmodifiable(authorizationTarget);
      _contextRefInvalid = !contextMetadataValid || !contextAnchorMatches;
      if (preserveContextPrompt) _inputController.clear();
      _lastEffectiveMode = restoredEffectiveMode;
      _pendingToolSelection = restoredPendingToolSelection;
      _pendingToolOrigin = restoredPendingToolOrigin;
      _pendingBaziArguments = restoredPendingBaziArguments;
      _pendingGuanshaArguments = restoredPendingGuanshaArguments;
      _pendingZiweiArguments = restoredPendingZiweiArguments;
      _pendingMeihuaArguments = restoredPendingMeihuaArguments;
      _pendingChengguArguments = restoredPendingChengguArguments;
      _pendingHuangdiSijiArguments = restoredPendingHuangdiSijiArguments;
      _pendingXiaoliurenArguments = restoredPendingXiaoliurenArguments;
      _pendingYiJingArguments = restoredPendingYiJingArguments;
      _pendingDosageArguments = restoredPendingDosageArguments;
      _pendingZiWuArguments = restoredPendingZiWuArguments;
      _pendingDreamArguments = restoredPendingDreamArguments;
      _pendingShoushengDebtArguments = restoredPendingShoushengDebtArguments;
      _pendingSavedChartsArguments = restoredPendingSavedChartsArguments;
      _messages
        ..clear()
        ..addAll(restoredMessages);
      _confirmedDraft = null;
      _pendingHistoryRestore = canRestoreContext ? restore : null;
      _pendingHistoryUserMessages = canRestoreContext
          ? replayableUserInputProjection.messages
          : const [];
      _pendingHistoryUserMessagesTruncated =
          canRestoreContext && replayableUserInputProjection.truncated;
      _contextResolutionError = contextRestoreError;
      _error = reasoningRecoveryFailed
          ? '历史消息已载入，但上一轮 Native 请求状态恢复失败；未自动重放。请检查后再继续。'
          : contextRestoreError == null && _status?.ready != true
              ? '历史消息已载入。模型加载完成后会自动恢复上下文，再继续对话。'
              : contextRestoreError;
    });
    if (_status?.ready == true) {
      await _restorePendingHistory();
    }
    _scrollToBottom();
  }

  Future<void> _restorePendingHistory() async {
    if (_restoringPendingHistory) return;
    _restoringPendingHistory = true;
    final generation = _historyRestoreGeneration;
    final targetConversationFuture = _conversationIdFuture;
    final restore = _pendingHistoryRestore;
    final userMessages = List<String>.unmodifiable(_pendingHistoryUserMessages);
    final userMessagesTruncated = _pendingHistoryUserMessagesTruncated;
    try {
      if (restore == null || _status?.ready != true) return;
      final conversationId = await targetConversationFuture;
      if (conversationId == null || conversationId <= 0) {
        throw StateError('历史会话缺少有效的持久化 ID，已阻止 Native 恢复。');
      }
      if (!mounted || generation != _historyRestoreGeneration) return;
    if (!await _validateActiveContext(
      traceContext: AiTraceContext.disabled(),
      route: 'history_restore',
    )) {
      _pendingHistoryRestore = null;
      _pendingHistoryUserMessages = const [];
      _pendingHistoryUserMessagesTruncated = false;
      return;
    }
    if (!mounted || generation != _historyRestoreGeneration) return;
    if (!mounted || generation != _historyRestoreGeneration) return;
    try {
      await _service.restoreConversation(
        conversationId: conversationId,
        restore: restore,
        userMessages: userMessages,
        userMessagesTruncated: userMessagesTruncated,
      );
      if (!mounted || generation != _historyRestoreGeneration) return;
      setState(() {
        _pendingHistoryRestore = null;
        _pendingHistoryUserMessages = const [];
        _pendingHistoryUserMessagesTruncated = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _historyRestoreGeneration) return;
      final failureMessage = error is PlatformException
          ? (localAiInputBudgetUserMessage(error) ??
              error.message ??
              error.code)
          : error.toString();
      setState(() => _error = '历史记录已显示，但模型上下文恢复失败：$failureMessage。请重新选择历史记录重试。');
    }
    } finally {
      final shouldRestoreLatestSelection =
          mounted &&
          generation != _historyRestoreGeneration &&
          _pendingHistoryRestore != null;
      _restoringPendingHistory = false;
      if (shouldRestoreLatestSelection) {
        await _restorePendingHistory();
      }
    }
  }
  Future<void> _recordTurnPersistenceNotStarted(
    AiTraceContext traceContext, {
    required String errorCode,
    String? mode,
  }) async {
    int? conversationId;
    try {
      conversationId = await _conversationIdFuture;
    } catch (_) {
      // The trace still records that no history row was written.
    }
    await _traceRecorder.record(
      traceContext,
      stage: AiTraceStage.persistence,
      status: AiTraceStatus.notStarted,
      conversationId: conversationId,
      mode: mode,
      errorCode: errorCode,
    );
  }

  _UserContextSnapshot _boundedUserContext({String? currentText}) {
    const maxUserMessages = 60;
    const maxContextCharacters = 10000;
    final allUserTurns = _messages
        .where((message) => message.isUser)
        .map((message) => message.text.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: true);
    final current = currentText?.trim();
    if (current != null && current.isNotEmpty) allUserTurns.add(current);

    final allText = allUserTurns.join('\n');
    var sourceTruncated = allUserTurns.length > maxUserMessages ||
        allText.contains('【较早历史已省略');
    final recentTurns = allUserTurns.length > maxUserMessages
        ? allUserTurns.skip(allUserTurns.length - maxUserMessages)
        : allUserTurns;
    final joined = recentTurns.join('\n');
    final boundedText = joined.length <= maxContextCharacters
        ? joined
        : joined.substring(joined.length - maxContextCharacters);
    if (joined.length > maxContextCharacters) sourceTruncated = true;

    return _UserContextSnapshot(
      text: boundedText,
      sourceTruncated: sourceTruncated,
    );
  }

  /// Projects the anchored contextual tool result into a request-local
  /// execution result. Only a complete SUCCEEDED result with source IDs is
  /// eligible; the caller fails closed otherwise instead of sending the raw
  /// snapshot text as user text.
  List<ReasoningExecutionResult> _contextualToolResultExecutionResults() {
    final result = widget.contextualToolResult;
    if (result == null) return const [];
    final snapshotId = widget.contextRef['snapshotId']?.trim() ?? '';
    final invocationId = snapshotId.isNotEmpty
        ? 'contextual-$snapshotId'
        : 'contextual-tool-result';
    final projected = ToolResultReasoningProjection.tryProject(
      result: result,
      invocationId: invocationId,
    );
    return projected == null
        ? const <ReasoningExecutionResult>[]
        : <ReasoningExecutionResult>[projected];
  }

  Future<void> _send() async {
    if (_modelControlBusy) {
      if (mounted) {
        setState(() => _error = '模型状态处理中，请稍候再发送。');
      }
      return;
    }
    if (_contextualInitializationPending) {
      // Sending during contextual conversation restore must not be dropped
      // silently: wait for initialization to finish, then continue normally.
      if (mounted) {
        setState(() {
          _sending = true;
          _error = null;
        });
      }
      try {
        await _conversationIdFuture;
      } catch (error) {
        if (mounted) {
          setState(() {
            _sending = false;
            _error = '对话上下文初始化失败：$error';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() => _sending = false);
    }
    final text = _inputController.text.trim();
    final imagePath = _imagePath;
    final cloudMediaAttachmentReady =
        imagePath != null && _cloudImageRuntimeReady;
    if (_sending ||
        (_statusUnknown && !cloudMediaAttachmentReady) ||
        (!_textRuntimeReady && !cloudMediaAttachmentReady) ||
        (text.isEmpty && imagePath == null)) {
      return;
    }

    // The anchored contextual tool result travels only as request-local
    // executionResults. A non-success or source-less result cannot be
    // projected and must not fall back to sending the raw snapshot text.
    final contextualExecutionResults = _contextualToolResultExecutionResults();
    if (widget.contextualToolResult != null &&
        contextualExecutionResults.isEmpty) {
      if (mounted) {
        setState(
          () => _error = '工具结果状态不是成功或缺少来源标识，未提交 AI 解释。',
        );
      }
      return;
    }

    final traceContext = _traceRecorder.start(
      stage: AiTraceStage.input,
      route: imagePath != null ? 'image' : 'text',
      mode: _tcmInterviewController?.canAnswer == true
          ? AssistantMode.consultation.name
          : _assistantMode.name,
    );
    final traceId = traceContext.traceId;
    if (!await _validateActiveContext(
      traceContext: traceContext,
      route: 'assistant_send',
    )) {
      return;
    }
    int conversationId;
    try {
      conversationId = await _requireConversationId();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
      return;
    }
    final activeTcmTask = _tcmInterviewController;
    if (activeTcmTask?.canAnswer == true) {
      if (imagePath != null) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.route,
          status: AiTraceStatus.failed,
          route: 'structured_interview_attachment_rejected',
          mode: AssistantMode.consultation.name,
          errorCode: 'ATTACHMENT_BLOCKED_DURING_STRUCTURED_INTERVIEW',
        );
        setState(() {
          _error = '请先完成当前结构化问诊步骤，再发送照片；附件不会被转换成规则答案。';
        });
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          mode: AssistantMode.consultation.name,
        );
        return;
      }
      if (text.isNotEmpty) {
        if (activeTcmTask!.pendingOptions.contains(text)) {
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.route,
            status: AiTraceStatus.succeeded,
            route: 'structured_interview_option',
            mode: AssistantMode.consultation.name,
            toolId: 'structured_diagnosis',
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.dispatch,
            status: AiTraceStatus.succeeded,
            route: 'structured_interview_option',
            mode: AssistantMode.consultation.name,
            toolId: 'structured_diagnosis',
          );
          _inputController.clear();
          await _handleTcmInterviewOption(
            text,
            traceContext: traceContext,
          );
          return;
        }
        if (activeTcmTask.canAcceptNaturalLanguageAnswer) {
          await _handleTcmInterviewNaturalLanguage(
            text,
            traceContext: traceContext,
          );
          return;
        }
        const clarification =
            '当前步骤需要使用下方 App 结构化控件。你的文字不会被转换为辨证条件；舌诊脉诊请打开选择器，寒热真假线索请使用下方多选项。';
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.route,
          status: AiTraceStatus.succeeded,
          route: 'structured_interview_clarification',
          mode: AssistantMode.consultation.name,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.succeeded,
          route: 'structured_interview_clarification',
          mode: AssistantMode.consultation.name,
        );
        setState(() {
          _lastEffectiveMode = AssistantMode.consultation;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: clarification,
          mode: AssistantMode.consultation,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
          mode: AssistantMode.consultation.name,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          mode: AssistantMode.consultation.name,
        );
        _scrollToBottom();
        return;
      }
    }

    var cloudMediaTaskSelected = false;
    if (imagePath != null) {
      try {
        cloudMediaTaskSelected = await _hasCloudMediaTaskSelection(
          AiTaskKind.imageUnderstanding,
        );
      } catch (error) {
        if (mounted) setState(() => _error = '云端附件任务配置读取失败：$error');
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.route,
          status: AiTraceStatus.failed,
          route: 'cloud_image_understanding',
          errorCode: 'AI_CLOUD_MEDIA_SELECTION_READ_FAILED',
        );
        return;
      }
    }

    final pendingSavedCharts = _pendingSavedChartsArguments;
    if (pendingSavedCharts != null && (imagePath != null)) {
      setState(() {
        _error = '命盘库选择和排盘类型确认只接受文字。请用文字补充，或发送“取消命盘查询”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:saved_charts_attachment_rejected',
        mode: (_lastEffectiveMode ?? AssistantMode.metaphysics).name,
        toolId: 'saved_charts',
        errorCode: 'SAVED_CHART_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        toolId: 'saved_charts',
      );
      return;
    }
    if (pendingSavedCharts != null && text.isNotEmpty) {
      final command = text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消命盘查询',
        '取消查看命盘',
        '取消命盘库',
        '停止命盘查询',
        '不看了',
        '不查了',
        '取消',
        '算了',
      }.contains(command);
      final mode = _lastEffectiveMode ?? AssistantMode.metaphysics;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:saved_charts'
            : 'tool_follow_up:saved_charts',
        mode: mode.name,
        toolId: 'saved_charts',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:saved_charts'
            : 'tool_follow_up:saved_charts',
        mode: mode.name,
        toolId: 'saved_charts',
      );
      if (cancelRequested) {
        const reply = '已取消本次命盘查询；没有读取或重新计算命盘。';
        setState(() {
          _pendingSavedChartsArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: mode,
          toolId: 'saved_charts',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingSavedCharts.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'saved_charts',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'saved_charts',
        );
        _scrollToBottom();
        return;
      }
      await _requestTool(
        text,
        AssistantToolRouter.savedCharts,
        mode: mode,
        arguments: pendingSavedCharts,
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingShoushengDebt = _pendingShoushengDebtArguments;
    if (pendingShoushengDebt != null && (imagePath != null)) {
      setState(() {
        _error = '受生债查询需要文字出生资料和明确的查询体系。请用文字补充，或发送“取消受生债查询”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:shousheng_attachment_rejected',
        mode: (_lastEffectiveMode ?? AssistantMode.tools).name,
        toolId: 'shousheng_debt',
        errorCode: 'SHOUSHENG_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: (_lastEffectiveMode ?? AssistantMode.tools).name,
        toolId: 'shousheng_debt',
      );
      return;
    }
    if (pendingShoushengDebt != null && text.isNotEmpty) {
      final command = text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消受生债',
        '取消受生债查询',
        '停止受生债查询',
        '不查了',
        '先不查',
        '算了',
        '取消',
      }.contains(command);
      final mode = _lastEffectiveMode ?? AssistantMode.tools;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:shousheng_debt'
            : 'tool_follow_up:shousheng_debt',
        mode: mode.name,
        toolId: 'shousheng_debt',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:shousheng_debt'
            : 'tool_follow_up:shousheng_debt',
        mode: mode.name,
        toolId: 'shousheng_debt',
      );
      if (cancelRequested) {
        const reply = '已取消本次受生债查询；尚未执行查询。';
        setState(() {
          _pendingShoushengDebtArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: mode,
          toolId: 'shousheng_debt',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingShoushengDebt.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'shousheng_debt',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'shousheng_debt',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.shoushengDebt,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingShoushengDebt.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.shoushengDebt,
        mode: mode,
        arguments: AssistantToolArguments(
          toolId: 'shousheng_debt',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingDream = _pendingDreamArguments;
    if (pendingDream != null && (imagePath != null)) {
      setState(() {
        _error = '周公解梦需要文字描述梦境情节；请用文字补充，或发送“取消解梦”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:dream_attachment_rejected',
        mode: (_lastEffectiveMode ?? AssistantMode.metaphysics).name,
        toolId: 'dream',
        errorCode: 'DREAM_DESCRIPTION_REQUIRES_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: (_lastEffectiveMode ?? AssistantMode.metaphysics).name,
        toolId: 'dream',
      );
      return;
    }
    if (pendingDream != null && text.isNotEmpty) {
      final command = text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      const cancelCommands = {
        '取消解梦',
        '停止解梦',
        '不用解梦了',
        '算了',
        '取消',
      };
      final cancelRequested = cancelCommands.contains(command);
      final mode = _lastEffectiveMode ?? AssistantMode.metaphysics;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:dream' : 'tool_follow_up:dream',
        mode: mode.name,
        toolId: 'dream',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:dream' : 'tool_follow_up:dream',
        mode: mode.name,
        toolId: 'dream',
      );
      if (cancelRequested) {
        const reply = '已取消本次解梦查询；尚未生成新的解释结果。';
        setState(() {
          _pendingDreamArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: mode,
          toolId: 'dream',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingDream.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'dream',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'dream',
        );
        _scrollToBottom();
        return;
      }
      final previousDescription = pendingDream['dream_text']?.trim() ?? '';
      final combinedDescription = [
        if (previousDescription.isNotEmpty) previousDescription,
        text,
      ].join('\n补充梦境细节：');
      await _requestTool(
        text,
        AssistantToolRouter.dream,
        mode: mode,
        arguments: AssistantToolArguments(
          toolId: 'dream',
          values: {'dream_text': combinedDescription},
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingHuangdiSiji = _pendingHuangdiSijiArguments;
    if (pendingHuangdiSiji != null &&
        (imagePath != null)) {
      setState(() {
        _error = '黄帝四季歌需要文字出生资料。请补充公历出生日期和当地钟表时间，或发送“取消四季歌”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:huangdi_siji_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'huangdi_siji',
        errorCode: 'HUANGDI_SIJI_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'huangdi_siji',
      );
      return;
    }
    if (pendingHuangdiSiji != null && text.isNotEmpty) {
      final cancellationCommand = text
          .trim()
          .replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消四季歌',
        '取消黄帝四季歌',
        '停止查询',
        '先不查',
        '算了',
        '取消',
      }.contains(cancellationCommand);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:huangdi_siji'
            : 'tool_follow_up:huangdi_siji',
        mode: AssistantMode.metaphysics.name,
        toolId: 'huangdi_siji',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:huangdi_siji'
            : 'tool_follow_up:huangdi_siji',
        mode: AssistantMode.metaphysics.name,
        toolId: 'huangdi_siji',
      );
      if (cancelRequested) {
        const reply = '已取消本次黄帝四季歌查询；尚未执行任何查询。';
        setState(() {
          _pendingHuangdiSijiArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'huangdi_siji',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingHuangdiSiji.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'huangdi_siji',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'huangdi_siji',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingHuangdiSiji.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.huangdiSiji,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'huangdi_siji',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingChenggu = _pendingChengguArguments;
    if (pendingChenggu != null && (imagePath != null)) {
      setState(() {
        _error = '称骨需要文字出生资料。请补充公历出生日期和当地钟表时间，或发送“取消称骨”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:chenggu_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'chenggu',
        errorCode: 'CHENGGU_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'chenggu',
      );
      return;
    }
    if (pendingChenggu != null && text.isNotEmpty) {
      final cancelRequested = [
        '取消称骨', '停止称骨', '不用称骨', '先不算', '算了', '取消'
      ].any(text.contains);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:chenggu' : 'tool_follow_up:chenggu',
        mode: AssistantMode.metaphysics.name,
        toolId: 'chenggu',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:chenggu' : 'tool_follow_up:chenggu',
        mode: AssistantMode.metaphysics.name,
        toolId: 'chenggu',
      );
      if (cancelRequested) {
        const reply = '已取消本次称骨；尚未执行任何计算。';
        setState(() {
          _pendingChengguArguments = null;
          _pendingHuangdiSijiArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'chenggu',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingChenggu.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'chenggu',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'chenggu',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingChenggu.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.chenggu,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'chenggu',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingMeihua = _pendingMeihuaArguments;
    if (pendingMeihua != null && (imagePath != null)) {
      setState(() {
        _error = '梅花起卦参数请用文字补充。数字起卦需提供两个正整数；时间或随机起卦请说明对应方式。也可以发送“取消起卦”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:meihua_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'meihua',
        errorCode: 'MEIHUA_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'meihua',
      );
      return;
    }
    if (pendingMeihua != null && text.isNotEmpty) {
      final cancelRequested =
          ['取消起卦', '停止起卦', '算了', '先不算', '不用起卦', '取消'].any(text.contains);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:meihua' : 'tool_follow_up:meihua',
        mode: AssistantMode.metaphysics.name,
        toolId: 'meihua',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:meihua' : 'tool_follow_up:meihua',
        mode: AssistantMode.metaphysics.name,
        toolId: 'meihua',
      );
      if (cancelRequested) {
        const reply = '已取消本次梅花起卦；尚未执行任何计算。';
        setState(() {
          _pendingMeihuaArguments = null;
          _pendingChengguArguments = null;
          _pendingHuangdiSijiArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'meihua',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingMeihua.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'meihua',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'meihua',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        text,
      );
      final previousMethod = pendingMeihua['method'];
      final followUpMethod = followUp['method'];
      final methodChanged =
          followUpMethod != null && followUpMethod != previousMethod;
      final mergedArguments = <String, String>{
        if (!methodChanged) ...pendingMeihua.values,
        if (methodChanged) ...{
          if (pendingMeihua['date'] != null)
            'date': pendingMeihua['date']!,
          if (followUpMethod == 'time' &&
              pendingMeihua['hour_branch'] != null)
            'hour_branch': pendingMeihua['hour_branch']!,
          if (followUpMethod == 'number' &&
              pendingMeihua['first'] != null)
            'first': pendingMeihua['first']!,
          if (followUpMethod == 'number' &&
              pendingMeihua['second'] != null)
            'second': pendingMeihua['second']!,
        },
        ...followUp.values,
      };
      final selectedMethod = mergedArguments['method'];
      if (selectedMethod == 'number') {
        final missingNumberKeys = <String>[
          if (mergedArguments['first']?.trim().isNotEmpty != true) 'first',
          if (mergedArguments['second']?.trim().isNotEmpty != true) 'second',
        ];
        final singleNumber = int.tryParse(text.trim());
        if (missingNumberKeys.isNotEmpty &&
            singleNumber != null &&
            singleNumber > 0 &&
            !followUp.values.containsKey(missingNumberKeys.first)) {
          // A bare number fills the next missing numeric slot in order.
          mergedArguments[missingNumberKeys.first] = singleNumber.toString();
        }
      }
      await _requestTool(
        text,
        AssistantToolRouter.meihua,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'meihua',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingGuansha = _pendingGuanshaArguments;
    if (pendingGuansha != null && (imagePath != null)) {
      setState(() {
        _error = '小儿关煞参数需要文字资料。请用文字补齐公历出生日期、出生时间、性别和可唯一识别的出生地点，或发送“取消关煞”结束本次测算。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:guansha_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'guansha',
        errorCode: 'GUANSHA_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'guansha',
      );
      return;
    }
    if (pendingGuansha != null && text.isNotEmpty) {
      final cancelText =
          text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消关煞',
        '取消测算',
        '停止测算',
        '先不算',
        '算了',
        '取消',
      }.contains(cancelText);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:guansha'
            : 'tool_follow_up:guansha',
        mode: AssistantMode.metaphysics.name,
        toolId: 'guansha',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:guansha'
            : 'tool_follow_up:guansha',
        mode: AssistantMode.metaphysics.name,
        toolId: 'guansha',
      );
      if (cancelRequested) {
        const reply = '已取消本次小儿关煞测算；尚未执行任何计算。';
        setState(() {
          _pendingGuanshaArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'guansha',
          toolStatus:
              AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingGuansha.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'guansha',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'guansha',
        );
        _scrollToBottom();
        return;
      }
      final extracted = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.guansha,
        text,
      );
      final merged = <String, String>{
        ...pendingGuansha.values,
        ...extracted.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.guansha,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'guansha',
          values: Map<String, String>.unmodifiable(merged),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingZiwei = _pendingZiweiArguments;
    if (pendingZiwei != null && (imagePath != null)) {
      setState(() {
        _error = '紫微排盘需要文本出生资料。请用文字补齐公历出生日期、出生时间、性别和出生地点，或发送“取消紫微”结束本次排盘。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:ziwei_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'ziwei',
        errorCode: 'ZIWEI_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'ziwei',
      );
      return;
    }
    if (pendingZiwei != null && text.isNotEmpty) {
      final cancelRequested = const {
        '取消紫微',
        '取消排盘',
        '停止排盘',
        '算了',
        '取消',
        '先不排',
      }.contains(text.trim());
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:ziwei' : 'tool_follow_up:ziwei',
        mode: AssistantMode.metaphysics.name,
        toolId: 'ziwei',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:ziwei' : 'tool_follow_up:ziwei',
        mode: AssistantMode.metaphysics.name,
        toolId: 'ziwei',
      );
      if (cancelRequested) {
        const reply = '已取消本次紫微排盘；尚未执行任何计算。';
        setState(() {
          _pendingZiweiArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'ziwei',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingZiwei.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'ziwei',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'ziwei',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwei,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingZiwei.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.ziwei,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'ziwei',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingBazi = _pendingBaziArguments;
    if (pendingBazi != null && (imagePath != null)) {
      setState(() {
        _error = '八字排盘需要文本出生资料。请先用文字补齐出生日期、时间、性别和出生地点，或发送“取消”结束本次排盘。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:bazi_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'bazi',
        errorCode: 'BAZI_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'bazi',
      );
      return;
    }
    if (pendingBazi != null && text.isNotEmpty) {
      final cancelRequested =
          ['取消', '算了', '先不排', '不用排了', '停止排盘'].any(text.contains);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:bazi' : 'tool_follow_up:bazi',
        mode: AssistantMode.metaphysics.name,
        toolId: 'bazi',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:bazi' : 'tool_follow_up:bazi',
        mode: AssistantMode.metaphysics.name,
        toolId: 'bazi',
      );
      if (cancelRequested) {
        const reply = '已取消本次八字排盘；尚未执行任何计算。';
        setState(() {
          _pendingBaziArguments = null;
          _pendingZiweiArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'bazi',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingBazi.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'bazi',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'bazi',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingBazi.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.bazi,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'bazi',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingXiaoliuren = _pendingXiaoliurenArguments;
    if (pendingXiaoliuren != null &&
        (imagePath != null)) {
      setState(() {
        _error = '小六壬起课需要文字资料。请用文字补齐公历日期、时辰和起课口径，或发送“取消小六壬”结束本次起课。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:xiaoliuren_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'xiaoliuren',
        errorCode: 'XIAOLIUREN_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'xiaoliuren',
      );
      return;
    }
    if (pendingXiaoliuren != null && text.isNotEmpty) {
      final cancelText =
          text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消小六壬',
        '取消起课',
        '停止起课',
        '算了',
        '先不算',
        '取消',
      }.contains(cancelText);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:xiaoliuren'
            : 'tool_follow_up:xiaoliuren',
        mode: AssistantMode.metaphysics.name,
        toolId: 'xiaoliuren',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested
            ? 'tool_cancel:xiaoliuren'
            : 'tool_follow_up:xiaoliuren',
        mode: AssistantMode.metaphysics.name,
        toolId: 'xiaoliuren',
      );
      if (cancelRequested) {
        const reply = '已取消本次小六壬起课；尚未执行任何计算。';
        setState(() {
          _pendingXiaoliurenArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'xiaoliuren',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingXiaoliuren.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'xiaoliuren',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'xiaoliuren',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingXiaoliuren.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.xiaoliuren,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'xiaoliuren',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingZiWu = _pendingZiWuArguments;
    if (pendingZiWu != null &&
        (imagePath != null)) {
      setState(() {
        _error = '子午流注计算需要明确的公历日期和本地时刻，请用文字补充；也可以发送“取消子午流注”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:ziwu_attachment_rejected',
        mode: AssistantMode.tools.name,
        toolId: 'ziwu_liuzhu',
        errorCode: 'ZIWU_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.tools.name,
        toolId: 'ziwu_liuzhu',
      );
      return;
    }
    if (pendingZiWu != null && text.isNotEmpty) {
      final cancelText =
          text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消子午流注',
        '取消时辰开穴',
        '取消开穴计算',
        '停止计算',
        '算了',
        '先不算',
        '取消',
      }.contains(cancelText);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:ziwu_liuzhu' : 'tool_follow_up:ziwu_liuzhu',
        mode: AssistantMode.tools.name,
        toolId: 'ziwu_liuzhu',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:ziwu_liuzhu' : 'tool_follow_up:ziwu_liuzhu',
        mode: AssistantMode.tools.name,
        toolId: 'ziwu_liuzhu',
      );
      if (cancelRequested) {
        const reply = '已取消本次子午流注计算；尚未执行计算。';
        setState(() {
          _pendingZiWuArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.tools,
          toolId: 'ziwu_liuzhu',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingZiWu.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'ziwu_liuzhu',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'ziwu_liuzhu',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingZiWu.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.ziwu,
        mode: AssistantMode.tools,
        arguments: AssistantToolArguments(
          toolId: 'ziwu_liuzhu',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingDosage = _pendingDosageArguments;
    if (pendingDosage != null &&
        (imagePath != null)) {
      setState(() {
        _error = '经方换算只需要文字数值、单位和必要的度量标准；请用文字补充，或发送“取消剂量换算”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:dosage_attachment_rejected',
        mode: AssistantMode.tools.name,
        toolId: 'dosage',
        errorCode: 'DOSAGE_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.tools.name,
        toolId: 'dosage',
      );
      return;
    }
    if (pendingDosage != null && text.isNotEmpty) {
      final cancelText =
          text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消剂量换算',
        '取消换算',
        '停止换算',
        '算了',
        '先不算',
        '取消',
      }.contains(cancelText);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:dosage' : 'tool_follow_up:dosage',
        mode: AssistantMode.tools.name,
        toolId: 'dosage',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:dosage' : 'tool_follow_up:dosage',
        mode: AssistantMode.tools.name,
        toolId: 'dosage',
      );
      if (cancelRequested) {
        const reply = '已取消本次单位换算；尚未执行计算。';
        setState(() {
          _pendingDosageArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.tools,
          toolId: 'dosage',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingDosage.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'dosage',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'dosage',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingDosage.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.dosage,
        mode: AssistantMode.tools,
        arguments: AssistantToolArguments(
          toolId: 'dosage',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    final pendingYiJing = _pendingYiJingArguments;
    if (pendingYiJing != null && (imagePath != null)) {
      setState(() {
        _error = '易经起卦参数请用文字补充；铜钱摇卦由 App 自动投掷，无需上传结果。也可以发送“取消易经起卦”结束本次操作。';
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.failed,
        route: 'tool_follow_up:yijing_attachment_rejected',
        mode: AssistantMode.metaphysics.name,
        toolId: 'yijing',
        errorCode: 'YIJING_PARAMETERS_REQUIRE_TEXT',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: AssistantMode.metaphysics.name,
        toolId: 'yijing',
      );
      return;
    }
    if (pendingYiJing != null && text.isNotEmpty) {
      final cancelText =
          text.trim().replaceAll(RegExp(r'[，。.!！?？]+$'), '');
      final cancelRequested = const {
        '取消易经',
        '取消易经起卦',
        '取消起卦',
        '停止起卦',
        '算了',
        '先不算',
        '取消',
      }.contains(cancelText);
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:yijing' : 'tool_follow_up:yijing',
        mode: AssistantMode.metaphysics.name,
        toolId: 'yijing',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
        route: cancelRequested ? 'tool_cancel:yijing' : 'tool_follow_up:yijing',
        mode: AssistantMode.metaphysics.name,
        toolId: 'yijing',
      );
      if (cancelRequested) {
        const reply = '已取消本次易经起卦；尚未执行任何计算。';
        setState(() {
          _pendingYiJingArguments = null;
          _pendingDosageArguments = null;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(const _InterviewMessage(text: reply, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: AssistantMode.metaphysics,
          toolId: 'yijing',
          toolStatus: AssistantToolExecutionStatus.cancelled.name.toUpperCase(),
          toolArguments: pendingYiJing.values,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          toolId: 'yijing',
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
          toolId: 'yijing',
        );
        _scrollToBottom();
        return;
      }
      final followUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        text,
      );
      final mergedArguments = <String, String>{
        ...pendingYiJing.values,
        ...followUp.values,
      };
      await _requestTool(
        text,
        AssistantToolRouter.yijing,
        mode: _lastEffectiveMode ?? AssistantMode.metaphysics,
        arguments: AssistantToolArguments(
          toolId: 'yijing',
          values: Map<String, String>.unmodifiable(mergedArguments),
        ),
        traceContext: traceContext,
        origin: _requirePendingToolOrigin(),
      );
      return;
    }

    var effectiveMode = _assistantMode;
    if (text.isNotEmpty &&
        imagePath == null &&
        !widget.contextualExplanationOnly) {
      ToolExecutionPlan? pendingExecutionPlan;
      var decision = AssistantConversationOrchestrator.resolve(
        query: text,
        selectedMode: _assistantMode,
        currentMode: _lastEffectiveMode,
        pendingToolSelection: _pendingToolSelection,
      );
      final mayUseBoundedIntentModel =
          decision.allowModelSelection &&
          decision.candidateTools.length >= 2 &&
          (decision.mode == AssistantMode.tools ||
              decision.mode == AssistantMode.metaphysics) &&
          !AssistantConversationOrchestrator.shouldExcludeFromIntentModel(text) &&
          _status?.ready == true;
      if (mayUseBoundedIntentModel && traceId != null) {
        setState(() => _sending = true);
        try {
          final resolution = await _service.resolveAssistantIntentWithTrace(
            query: text,
            candidates: decision.candidateTools
                .map(
                  (tool) => LocalAiIntentCandidate(
                    id: tool.id,
                    title: tool.title,
                    description: tool.description,
                    planEligible:
                        AssistantToolExecutionPlanBuilder.supportsPlan(tool.id),
                  ),
                )
                .toList(growable: false),
            traceId: traceId,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.succeeded,
            route: 'bounded_intent_selection',
            mode: decision.mode.name,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.succeeded,
            route: 'bounded_intent_selection',
            mode: decision.mode.name,
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.succeeded,
            route: 'bounded_intent_selection:${resolution.action.name}',
            mode: decision.mode.name,
          );
          if (resolution.action == LocalAiIntentAction.plan &&
              _pendingToolSelection) {
            decision = AssistantDispatchDecision(
              mode: decision.mode,
              clarification:
                  '当前正在确认一个待执行的单工具步骤；多工具计划只能从新的完整请求开始，请重新描述全部操作。',
            );
          } else if (resolution.action == LocalAiIntentAction.plan) {
            final planBuild = AssistantToolExecutionPlanBuilder.build(
              planId: traceId,
              query: text,
              candidates: decision.candidateTools,
              orderedToolIds: resolution.toolIds,
            );
            if (planBuild.isValid) {
              pendingExecutionPlan = planBuild.plan;
            } else {
              decision = AssistantDispatchDecision(
                mode: decision.mode,
                clarification:
                    '计划参数预检未通过，尚未执行任何工具：${planBuild.errors.join('；')}。请补充或修正输入后重新发送。',
              );
            }
          } else if (resolution.action == LocalAiIntentAction.select) {
            AssistantToolDefinition? selectedTool;
            for (final candidate in decision.candidateTools) {
              if (candidate.id == resolution.toolId) {
                selectedTool = candidate;
                break;
              }
            }
            if (selectedTool != null) {
              decision = AssistantDispatchDecision(
                mode: decision.mode,
                tool: selectedTool,
                toolArguments:
                    AssistantConversationOrchestrator.argumentsFor(
                  selectedTool,
                  text,
                ),
              );
            }
          }
        } catch (error) {
          // E4B is advisory only. A native failure or invalid schema falls
          // back to the deterministic L0 clarification; it never dispatches.
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.nativeInference,
            status: AiTraceStatus.unknown,
            route: 'bounded_intent_selection',
            mode: decision.mode.name,
            errorCode: 'INTENT_CLASSIFICATION_FAILED',
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.modelOutput,
            status: AiTraceStatus.failed,
            route: 'bounded_intent_selection',
            mode: decision.mode.name,
            errorCode: 'INTENT_OUTPUT_INVALID',
          );
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.resultValidation,
            status: AiTraceStatus.notStarted,
            route: 'fallback_to_deterministic_l0',
            mode: decision.mode.name,
          );
        } finally {
          if (mounted) setState(() => _sending = false);
        }
        if (!mounted) return;
      }
      final wasPendingToolSelection = _pendingToolSelection;
      effectiveMode = decision.mode;
      _pendingToolSelection = pendingExecutionPlan == null
          ? decision.expectsToolSelection
          : false;
      final resolvedRoute = pendingExecutionPlan != null
          ? 'ai_multi_tool_plan'
          : decision.needsClarification
              ? 'clarification'
              : decision.tool != null
              ? 'tool:${decision.tool!.id}'
              : 'model';
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: resolvedRoute,
        mode: effectiveMode.name,
        toolId: decision.tool?.id,
      );
      if (decision.needsClarification && pendingExecutionPlan == null) {
        if (decision.expectsToolSelection) {
          _pendingToolOrigin = InvocationOrigin.aiDispatch;
        }
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.succeeded,
          route: 'clarification',
          mode: effectiveMode.name,
        );
        final clarification = decision.clarification!;
        setState(() {
          _lastEffectiveMode = effectiveMode;
          _messages
            ..add(_InterviewMessage(text: text, isUser: true))
            ..add(_InterviewMessage(text: clarification, isUser: false));
          _error = null;
        });
        _inputController.clear();
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: clarification,
          mode: effectiveMode,
          expectsToolSelection: decision.expectsToolSelection,
          traceId: traceId,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.succeeded,
        );
        _scrollToBottom();
        return;
      }
      if (pendingExecutionPlan != null) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.succeeded,
          route: 'ai_multi_tool_plan',
          mode: effectiveMode.name,
        );
        await _executeHeadlessToolPlan(
          text,
          pendingExecutionPlan,
          decision.candidateTools,
          mode: effectiveMode,
          traceContext: traceContext,
        );
        return;
      }
      if (decision.tool != null) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.succeeded,
          route: 'tool',
          mode: effectiveMode.name,
          toolId: decision.tool!.id,
        );
        await _requestTool(
          text,
          decision.tool!,
          mode: effectiveMode,
          arguments: decision.toolArguments,
          traceContext: traceContext,
          origin: wasPendingToolSelection
              ? _requirePendingToolOrigin()
              : InvocationOrigin.aiDispatch,
        );
        return;
      }
    } else if (widget.contextualExplanationOnly) {
      // A contextual sheet is anchored to an already-resolved excerpt/result.
      // Never route its payload back into a tool dispatcher that could recalculate it.
      effectiveMode = _assistantMode;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.route,
        status: AiTraceStatus.succeeded,
        route: 'contextual_explanation_only',
        mode: effectiveMode.name,
      );
    } else if (_assistantMode == AssistantMode.automatic) {
      // 照片附件默认进入问诊域；不凭附件类型猜测排盘或学习任务。
      _pendingToolSelection = false;
      effectiveMode = AssistantMode.consultation;
    }
    if (!_textRuntimeReady && !cloudMediaAttachmentReady) {
      setState(() => _error = _cloudTextSelected
          ? '\u4e91\u7aef AI \u6388\u6743\u6216\u603b\u5f00\u5173\u672a\u5f00\u653e'
          : '\u8bf7\u5148\u5b89\u88c5\u5e76\u52a0\u8f7d\u672c\u5730\u6a21\u578b\u3002');
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: effectiveMode.name,
        errorCode: _cloudTextSelected
            ? 'AI_CLOUD_ACCESS_UNAVAILABLE'
            : 'LOCAL_MODEL_NOT_READY',
      );
      return;
    }

    final userLabel = text.isNotEmpty ? text : '已附加一张舌象照片';
    setState(() {
      _lastEffectiveMode = effectiveMode;
      _messages.add(_InterviewMessage(text: userLabel, isUser: true));
      _sending = true;
      _error = null;
    });
    _scrollToBottom();

    var nativeInferenceCompleted = false;
    var resultValidationCompleted = false;
    var persistenceStarted = false;
    var persistenceRecorded = false;
    final cloudTextTurn = _cloudTextSelected && !cloudMediaTaskSelected;
    final cloudMediaTurn = cloudMediaTaskSelected && imagePath != null;
    final cloudRemoteTurn = cloudTextTurn || cloudMediaTurn;
    var cloudInferenceReturned = false;
    try {
      final turnResponse = await _sendTextWithKnowledgeContext(
        text,
        conversationId: conversationId,
        mode: effectiveMode,
        traceContext: traceContext,
        attachmentPath: imagePath,
        attachmentType: imagePath != null
            ? ReasoningAttachmentType.image
            : null,
        cloudMediaTaskSelected: cloudMediaTaskSelected,
        executionResults: contextualExecutionResults,
      );
      final reply = turnResponse.text;
      cloudInferenceReturned = cloudRemoteTurn;
      nativeInferenceCompleted =
          turnResponse.nativeInferenceStatus == AiTraceStatus.succeeded;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: turnResponse.nativeInferenceStatus,
        mode: effectiveMode.name,
        errorCode: turnResponse.nativeInferenceStatus == AiTraceStatus.unknown
            ? 'NATIVE_REASONING_STATUS_UNKNOWN'
            : null,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.modelOutput,
        status: turnResponse.protocolValidated
            ? AiTraceStatus.succeeded
            : AiTraceStatus.failed,
        mode: effectiveMode.name,
        sourceIds: turnResponse.sourceIds,
        errorCode: turnResponse.protocolFailureCode,
        evidenceTrace: turnResponse.modelOutputEvidenceTrace,
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: turnResponse.protocolValidated
            ? AiTraceStatus.succeeded
            : AiTraceStatus.failed,
        mode: effectiveMode.name,
        sourceIds: turnResponse.sourceIds,
        errorCode: turnResponse.protocolFailureCode,
        evidenceTrace: turnResponse.adapterResultEvidenceTrace,
      );
      resultValidationCompleted = true;
      persistenceStarted = true;
      if (turnResponse.protocolValidated) {
        final persisted = await _persistSuccessfulTurn(
          userText: text,
          assistantText: reply,
          mode: effectiveMode,
          traceId: traceId,
          attachmentType: imagePath != null ? '照片' : null,
          sourceIds: turnResponse.sourceIds,
          knowledgeStatus: turnResponse.knowledgeStatus,
          reasoningRequestId: turnResponse.reasoningRequestId,
          historyBudgetState: turnResponse.persistedHistoryBudgetState,
          historyKeptTurns: turnResponse.persistedHistoryKeptTurns,
          toolId: turnResponse.toolId,
          toolStatus: turnResponse.toolStatus,
          toolArguments: turnResponse.toolArguments,
        );
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: persisted ? AiTraceStatus.succeeded : AiTraceStatus.failed,
          mode: effectiveMode.name,
          sourceIds: turnResponse.sourceIds,
          errorCode: persisted ? null : 'PERSISTENCE_FAILED',
        );
      } else {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.persistence,
          status: AiTraceStatus.notApplicable,
          mode: effectiveMode.name,
          errorCode: 'PROTOCOL_REJECTED_NO_SUCCESS_PERSISTENCE',
        );
      }
      persistenceRecorded = true;
      await _deleteCachedAttachments([imagePath]);
      final refreshedStatus = cloudRemoteTurn ? _status : await _readNativeStatus();
      if (!mounted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.notApplicable,
          mode: effectiveMode.name,
          errorCode: 'SCREEN_DISPOSED',
        );
        return;
      }
      if (turnResponse.protocolValidated) {
        _inputController.clear();
      }
      final nativeRuntimeUnavailable =
          refreshedStatus != null && !refreshedStatus.ready;
      setState(() {
        _status = refreshedStatus;
        _statusUnknown = !cloudRemoteTurn && refreshedStatus == null;
        if (nativeRuntimeUnavailable) {
          _messages
            ..clear()
            ..add(const _InterviewMessage(
              text: '本轮回复已生成，但原生模型已变为未加载状态。旧会话已结束；以下回复仅供查看，重新加载后请开始新对话。',
              isUser: false,
            ))
            ..add(_InterviewMessage(
              text: reply,
              isUser: false,
              sourceIds: turnResponse.sourceIds,
              onSourceTap: _openKnowledgeSource,
              knowledgeStatus: turnResponse.knowledgeStatus,
              contextBoundaryNotice: turnResponse.contextBoundaryNotice,
            ));
          _confirmedDraft = null;
        } else {
          _messages.add(_InterviewMessage(
            text: reply,
            isUser: false,
            sourceIds: turnResponse.sourceIds,
            onSourceTap: _openKnowledgeSource,
            knowledgeStatus: turnResponse.knowledgeStatus,
            contextBoundaryNotice: turnResponse.contextBoundaryNotice,
          ));
        }
        _sending = false;
        _imagePath = null;
                _error = !cloudRemoteTurn && refreshedStatus == null
            ? '\u672c\u5730\u6a21\u578b\u72b6\u6001\u6682\u4e0d\u53ef\u7528\u3002'
            : turnResponse.protocolValidated
                ? null
                : '\u6a21\u578b\u7ed3\u6784\u5316\u56de\u7b54\u5df2\u62d2\u7edd\uff0c\u672a\u5199\u5165\u6210\u529f\u5386\u53f2\u3002';
      });
      _scrollToBottom();
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: turnResponse.protocolValidated
            ? AiTraceStatus.succeeded
            : AiTraceStatus.failed,
        mode: effectiveMode.name,
        sourceIds: turnResponse.sourceIds,
        errorCode: turnResponse.protocolFailureCode,
      );
    } on PlatformException catch (error) {
      final emptyReply = error.code == 'EMPTY_REPLY';
      final traceMismatch = error.code == 'TRACE_ID_MISMATCH';
      if (!cloudRemoteTurn && !nativeInferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.nativeInference,
          status: emptyReply
              ? AiTraceStatus.succeeded
              : AiTraceStatus.unknown,
          mode: effectiveMode.name,
          errorCode: emptyReply
              ? null
              : traceMismatch
                  ? 'TRACE_ID_MISMATCH'
                  : 'NATIVE_CALL_FAILED',
          nativeErrorCode: error.code,
          nativeErrorMessage: error.message,
        );
      }
      if (!resultValidationCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: emptyReply
              ? AiTraceStatus.failed
              : traceMismatch
                  ? AiTraceStatus.unknown
                  : AiTraceStatus.notStarted,
          mode: effectiveMode.name,
          errorCode: emptyReply
              ? 'MODEL_REPLY_INVALID'
              : traceMismatch
                  ? 'TRACE_ID_MISMATCH'
                  : null,
        );
      }
      if (!persistenceRecorded) {
        if (persistenceStarted) {
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.persistence,
            status: AiTraceStatus.unknown,
            mode: effectiveMode.name,
            errorCode: 'PERSISTENCE_STATE_UNKNOWN',
          );
        } else {
          await _recordTurnPersistenceNotStarted(
            traceContext,
            errorCode: 'NATIVE_TURN_NOT_PERSISTED',
            mode: effectiveMode.name,
          );
        }
      }
      final refreshedStatus = cloudRemoteTurn ? _status : await _readNativeStatus();
      if (!mounted) {
        await _deleteCachedAttachments([imagePath]);
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.notApplicable,
          mode: effectiveMode.name,
          errorCode: 'SCREEN_DISPOSED',
        );
        return;
      }
      setState(() {
        _status = refreshedStatus;
        _statusUnknown = !cloudRemoteTurn && refreshedStatus == null;
        if (_messages.isNotEmpty &&
            _messages.last.isUser &&
            _messages.last.text == userLabel) {
          _messages.removeLast();
        }
        final nativeRuntimeUnavailable =
            refreshedStatus != null && !refreshedStatus.ready;
        if (nativeRuntimeUnavailable) {
          _messages
            ..clear()
            ..add(const _InterviewMessage(
              text: '本地模型已变为未加载状态，旧会话已结束。编辑框中的内容和附件仍保留；重新加载后可重新发送。',
              isUser: false,
            ));
          _confirmedDraft = null;
        }
        _sending = false;
        final nativeCommitUnknown =
            error.code == 'REASONING_FINALIZE_ACK_UNKNOWN' ||
            error.code == 'REASONING_REJECT_ACK_UNKNOWN';
        // Authorization denial must not be reported as a model failure; keep
        // the raw Native code visible for diagnosis.
        final accessMessage = aiAccessFailureMessage(error);
        // Budget rejections are deterministic pre-dispatch failures. Show the
        // readable reason without Native tokenizer counts or raw exception text
        // (the raw message remains in TRACE as native_error_message).
        final budgetMessage = localAiInputBudgetUserMessage(error);
        final message = accessMessage != null
            ? '$accessMessage（${error.code}）'
            : budgetMessage ?? error.message ?? '本地推理失败';
        _error = cloudRemoteTurn
            ? (cloudInferenceReturned
                ? '\u4e91\u7aef\u56de\u7b54\u5df2\u8fd4\u56de\uff0c\u4f46\u672c\u8f6e\u4f1a\u8bdd\u8bb0\u5f55\u672a\u80fd\u5b8c\u6574\u786e\u8ba4\uff1b\u8bf7\u5148\u68c0\u67e5\u5386\u53f2\uff0c\u4e0d\u8981\u7acb\u5373\u91cd\u53d1\u3002'
                : (cloudMediaTurn ? '\u4e91\u7aef\u9644\u4ef6\u4efb\u52a1\u5931\u8d25\uff1a' : '\u4e91\u7aef\u6587\u672c\u8bf7\u6c42\u5931\u8d25\uff1a') + error.code + '\u3002\u672a\u81ea\u52a8\u91cd\u8bd5\uff0c\u4e5f\u672a\u5207\u6362\u5230\u672c\u5730\u6a21\u578b\u3002')
            : nativeCommitUnknown
                ? 'Native \u63d0\u4ea4\u786e\u8ba4\u72b6\u6001\u672a\u77e5\uff1a\u672c\u8f6e\u672a\u81ea\u52a8\u91cd\u653e\uff0c\u4e5f\u672a\u5199\u5165\u6210\u529f\u5386\u53f2\u3002\u8bf7\u5148\u786e\u8ba4\u4f1a\u8bdd\u72b6\u6001\u540e\u518d\u7ee7\u7eed\u3002'
                : refreshedStatus == null
                    ? message + '\uff1b\u65e0\u6cd5\u786e\u8ba4\u672c\u5730\u6a21\u578b\u72b6\u6001\uff0c\u8bf7\u91cd\u65b0\u68c0\u67e5\u540e\u7ee7\u7eed\u3002'
                    : message;
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: effectiveMode.name,
        errorCode: error.code,
      );
    } catch (error) {
      if (cloudTextTurn && !cloudInferenceReturned) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.dispatch,
          status: AiTraceStatus.unknown,
          route: 'cloud_text_reasoning',
          mode: effectiveMode.name,
          errorCode: 'AI_CLOUD_DISPATCH_FAILED',
        );
      } else if (!cloudRemoteTurn && !nativeInferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.unknown,
          mode: effectiveMode.name,
          errorCode: 'NATIVE_CALL_FAILED',
        );
      }
      if (!resultValidationCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: nativeInferenceCompleted
              ? AiTraceStatus.unknown
              : AiTraceStatus.notStarted,
          mode: effectiveMode.name,
          errorCode: nativeInferenceCompleted ? 'RESULT_STATE_UNKNOWN' : null,
        );
      }
      if (!persistenceRecorded) {
        if (persistenceStarted) {
          await _traceRecorder.record(
            traceContext,
            stage: AiTraceStage.persistence,
            status: AiTraceStatus.unknown,
            mode: effectiveMode.name,
            errorCode: 'PERSISTENCE_STATE_UNKNOWN',
          );
        } else {
          await _recordTurnPersistenceNotStarted(
            traceContext,
            errorCode: 'NATIVE_TURN_NOT_PERSISTED',
            mode: effectiveMode.name,
          );
        }
      }
      final refreshedStatus = cloudRemoteTurn ? _status : await _readNativeStatus();
      if (!mounted) {
        await _deleteCachedAttachments([imagePath]);
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: AiTraceStatus.notApplicable,
          mode: effectiveMode.name,
          errorCode: 'SCREEN_DISPOSED',
        );
        return;
      }
      setState(() {
        _status = refreshedStatus;
        _statusUnknown = !cloudRemoteTurn && refreshedStatus == null;
        if (_messages.isNotEmpty &&
            _messages.last.isUser &&
            _messages.last.text == userLabel) {
          _messages.removeLast();
        }
        final nativeRuntimeUnavailable =
            refreshedStatus != null && !refreshedStatus.ready;
        if (nativeRuntimeUnavailable) {
          _messages
            ..clear()
            ..add(const _InterviewMessage(
              text: '本地模型已变为未加载状态，旧会话已结束。编辑框中的内容和附件仍保留；重新加载后可重新发送。',
              isUser: false,
            ));
          _confirmedDraft = null;
        }
        _sending = false;
        _error = cloudRemoteTurn
            ? (cloudInferenceReturned
                ? '\u4e91\u7aef\u56de\u7b54\u5df2\u8fd4\u56de\uff0c\u4f46\u672c\u8f6e\u4f1a\u8bdd\u8bb0\u5f55\u672a\u80fd\u5b8c\u6574\u786e\u8ba4\uff1b\u8bf7\u5148\u68c0\u67e5\u5386\u53f2\uff0c\u4e0d\u8981\u7acb\u5373\u91cd\u53d1\u3002'
                : (cloudMediaTurn ? '\u4e91\u7aef\u9644\u4ef6\u4efb\u52a1\u5931\u8d25\uff1a' : '\u4e91\u7aef\u6587\u672c\u8bf7\u6c42\u5931\u8d25\uff1a') + error.toString() + '\u3002\u672a\u81ea\u52a8\u91cd\u8bd5\uff0c\u4e5f\u672a\u5207\u6362\u5230\u672c\u5730\u6a21\u578b\u3002')
            : refreshedStatus == null
                ? '\u56de\u590d\u5931\u8d25\uff1a' + error.toString() + '\uff1b\u65e0\u6cd5\u786e\u8ba4\u672c\u5730\u6a21\u578b\u72b6\u6001\uff0c\u8bf7\u91cd\u65b0\u68c0\u67e5\u540e\u7ee7\u7eed\u3002'
                : '\u56de\u590d\u5931\u8d25\uff1a' + error.toString();
      });
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.finalRender,
        status: AiTraceStatus.succeeded,
        mode: effectiveMode.name,
        errorCode: persistenceStarted && !persistenceRecorded
            ? 'PERSISTENCE_STATE_UNKNOWN'
            : cloudRemoteTurn
                ? 'AI_CLOUD_DISPATCH_FAILED'
                : nativeInferenceCompleted
                    ? 'RESULT_STATE_UNKNOWN'
                    : 'NATIVE_CALL_FAILED',
      );
    }

    // Start queued Local Embedding only after this turn has finished.
    // The current answer therefore gets first use of the Native AI queue.
    if (mounted) {
      _startEmbeddingIndexSetupAfterTurn();
    }
  }

  Future<void> _extractSymptoms() async {
    if (_attachmentBusy || _modelControlBusy || _sending || _extracting) return;
    setState(() {
      _extracting = true;
      _error = null;
    });
    final traceContext = _traceRecorder.start(
      stage: AiTraceStage.input,
      route: 'symptom_extraction',
      mode: 'consultation',
    );
    Future<void> recordFinalRender({String? errorCode}) =>
        _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.finalRender,
          status: mounted
              ? AiTraceStatus.succeeded
              : AiTraceStatus.notApplicable,
          mode: 'consultation',
          errorCode: errorCode,
        );
    var nativeInferenceCompleted = false;
    var resultValidationCompleted = false;
    final userContextSnapshot = _boundedUserContext();
    try {
      final traceId = traceContext.traceId;
      final schemaController = TcmInterviewConversationController(
        defaultGender: SettingsRepository.instance.defaultGender,
      );
      final questionSchema = schemaController.symptomQuestionSchema;
      final conversationId = await _requireConversationId();
      final draft = traceId == null
          ? await _service.extractSymptomsWithQuestionSchema(
              conversationId: conversationId,
              sourceText: userContextSnapshot.text,
              questionSchema: questionSchema,
            )
          : await _service.extractSymptomsWithQuestionSchemaAndTrace(
              conversationId: conversationId,
              traceId: traceId,
              sourceText: userContextSnapshot.text,
              questionSchema: questionSchema,
            );
      nativeInferenceCompleted = true;
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.succeeded,
        mode: 'consultation',
      );
      await _traceRecorder.record(
        traceContext,
        stage: AiTraceStage.resultValidation,
        status: AiTraceStatus.succeeded,
        mode: 'consultation',
      );
      resultValidationCompleted = true;
      if (!mounted) {
        await recordFinalRender(errorCode: 'SCREEN_DISPOSED');
        return;
      }
      setState(() => _extracting = false);
      if (draft.summaryLines.isEmpty) {
        setState(() => _error = draft.sourceTruncated
            ? '原始输入记录曾被裁剪，但本次未提取到可核对内容。请补充遗漏描述后重新整理。'
            : '目前没有提取到明确的自述信息，请补充描述后再整理。');
        await recordFinalRender(errorCode: 'EMPTY_SYMPTOM_DRAFT');
        return;
      }

      final confirmedAnswers = await showFoldAwareDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) {
          var checked = false;
          final accepted = <String, bool>{
            for (final candidate in draft.questionCandidates)
              candidate.questionId: false,
          };
          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('核对症状整理'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '以下内容仅根据你提供的文字整理，不包含舌象照片观察。请逐项核对；未提及的信息不会自动补全。',
                      style: TextStyle(fontSize: AppType.caption, height: 1.45),
                    ),
                    if (draft.sourceTruncated) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _buildSourceTruncationWarning(context),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    ...draft.summaryLines.map(
                      (line) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Text(line, style: const TextStyle(fontSize: AppType.caption)),
                      ),
                    ),
                    if (draft.questionCandidates.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      const Text(
                        'AI 根据原文提出以下十问候选。只有你逐项勾选的答案才会写入原规则问诊；未勾选或不确定的项目仍由问诊追问。',
                        style: TextStyle(fontSize: AppType.caption, height: 1.45),
                      ),
                      ...draft.questionCandidates.map((candidate) => CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: accepted[candidate.questionId] == true,
                            onChanged: (value) => setDialogState(() {
                              accepted[candidate.questionId] = value == true;
                            }),
                            title: Text(
                              candidate.question + '：' + candidate.answer,
                              style: const TextStyle(fontSize: AppType.caption),
                            ),
                            subtitle: Text(
                              '原文证据：' + candidate.evidence,
                              style: const TextStyle(fontSize: AppType.micro),
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                          )),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: checked,
                      onChanged: (value) =>
                          setDialogState(() => checked = value == true),
                      title: const Text(
                        '我已核对上面的自述摘要',
                        style: TextStyle(fontSize: AppType.caption),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('返回修改'),
                ),
                FilledButton(
                  onPressed: checked
                      ? () => Navigator.pop(dialogContext, {
                          for (final candidate in draft.questionCandidates)
                            if (accepted[candidate.questionId] == true)
                              candidate.questionId: candidate.answer,
                        })
                      : null,
                  child: const Text('确认这份整理'),
                ),
              ],
            ),
          );
        },
      );

      if (!mounted || confirmedAnswers == null) {
        await recordFinalRender(
          errorCode: mounted ? 'USER_CANCELLED_DRAFT_REVIEW' : 'SCREEN_DISPOSED',
        );
        return;
      }
      setState(() {
        _confirmedDraft = draft;
        _confirmedTenAnswers = Map<String, String>.unmodifiable(confirmedAnswers);
      });
      await recordFinalRender();
    } on PlatformException catch (error) {
      final traceMismatch = error.code == 'TRACE_ID_MISMATCH';
      final emptyReply = error.code == 'EMPTY_REPLY';
      if (!nativeInferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.nativeInference,
          status: emptyReply
              ? AiTraceStatus.succeeded
              : AiTraceStatus.unknown,
          mode: 'consultation',
          errorCode: traceMismatch
              ? 'TRACE_ID_MISMATCH'
              : emptyReply
                  ? null
                  : 'NATIVE_CALL_FAILED',
        );
      }
      if (!resultValidationCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: emptyReply
              ? AiTraceStatus.failed
              : traceMismatch
                  ? AiTraceStatus.unknown
                  : AiTraceStatus.notStarted,
          mode: 'consultation',
          errorCode: emptyReply
              ? 'MODEL_REPLY_INVALID'
              : traceMismatch
                  ? 'TRACE_ID_MISMATCH'
                  : null,
        );
      }
      if (!mounted) {
        await recordFinalRender(errorCode: 'SCREEN_DISPOSED');
        return;
      }
      setState(() {
        _extracting = false;
        _error = error.message ?? '症状整理失败';
      });
      await recordFinalRender(errorCode: error.code);
    } on FormatException catch (error) {
      if (!nativeInferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.succeeded,
          mode: 'consultation',
        );
      }
      if (!resultValidationCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: AiTraceStatus.failed,
          mode: 'consultation',
          errorCode: 'MODEL_OUTPUT_INVALID',
        );
      }
      if (!mounted) {
        await recordFinalRender(errorCode: 'SCREEN_DISPOSED');
        return;
      }
      setState(() {
        _extracting = false;
        _error = error.message;
      });
      await recordFinalRender(errorCode: 'MODEL_OUTPUT_INVALID');
    } catch (error) {
      if (!nativeInferenceCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.nativeInference,
          status: AiTraceStatus.unknown,
          mode: 'consultation',
          errorCode: 'NATIVE_CALL_FAILED',
        );
      }
      if (!resultValidationCompleted) {
        await _traceRecorder.record(
          traceContext,
          stage: AiTraceStage.resultValidation,
          status: nativeInferenceCompleted
              ? AiTraceStatus.unknown
              : AiTraceStatus.notStarted,
          mode: 'consultation',
          errorCode: nativeInferenceCompleted ? 'RESULT_STATE_UNKNOWN' : null,
        );
      }
      if (!mounted) {
        await recordFinalRender(errorCode: 'SCREEN_DISPOSED');
        return;
      }
      setState(() {
        _extracting = false;
        _error = '症状整理失败：$error';
      });
      await recordFinalRender(
        errorCode: nativeInferenceCompleted
            ? 'RESULT_STATE_UNKNOWN'
            : 'NATIVE_CALL_FAILED',
      );
    }
  }

  Future<void> _releaseModel() async {
    if (_attachmentBusy ||
        _modelControlBusy ||
        _sending ||
        _extracting ||
        _statusUnknown ||
        _status?.ready != true) {
      return;
    }
    setState(() => _modelControlBusy = true);
    try {
      final paths = <String?>[_imagePath];
      final status = await _service.releaseModel();
      await _deleteCachedAttachments(paths);
      if (!mounted) return;
      setState(() {
        _status = status;
        _messages
          ..clear()
          ..add(const _InterviewMessage(
            text: '模型已释放，设备内存已归还。再次使用时可重新加载。',
            isUser: false,
          ));
        _confirmedDraft = null;
        _imagePath = null;
                _error = null;
      });
    } on PlatformException catch (error) {
      await _handleModelControlFailure(
        errorMessage: error.message ?? '无法释放模型',
        unavailableMessage: '释放操作发生错误，但原生模型运行态已清空。重新加载后可继续使用。',
      );
    } catch (error) {
      await _handleModelControlFailure(
        errorMessage: '无法释放模型：$error',
        unavailableMessage: '释放操作发生错误，但原生模型运行态已清空。重新加载后可继续使用。',
      );
    } finally {
      if (mounted) setState(() => _modelControlBusy = false);
    }
  }

  Future<void> _handleModelControlFailure({
    required String errorMessage,
    required String unavailableMessage,
  }) async {
    final refreshedStatus = await _readNativeStatus();
    if (refreshedStatus == null) {
      if (!mounted) return;
      setState(() {
        _status = null;
        _statusUnknown = true;
        _error = '$errorMessage；无法确认原生模型状态，请重新检查后再继续。';
      });
      return;
    }
    final nativeRuntimeUnavailable = !refreshedStatus.ready;
    if (nativeRuntimeUnavailable) {
      await _deleteCachedAttachments([_imagePath]);
    }
    if (!mounted) return;
    setState(() {
      _status = refreshedStatus;
      _statusUnknown = false;
      if (nativeRuntimeUnavailable) {
        _messages
          ..clear()
          ..add(_InterviewMessage(text: unavailableMessage, isUser: false));
        _confirmedDraft = null;
        _imagePath = null;
              }
      _error = errorMessage;
    });
  }
  Future<void> _resetConversation() async {
    if (_attachmentBusy ||
        _modelControlBusy ||
        _sending ||
        _extracting ||
        _statusUnknown ||
        _status?.ready != true) {
      return;
    }
    setState(() => _modelControlBusy = true);
    int? uncommittedConversationId;
    try {
      final paths = <String?>[_imagePath];
      final nextConversationId = await _createNewConversation();
      if (nextConversationId == null || nextConversationId <= 0) {
        throw StateError('无法创建新的持久化会话；原会话未重置。');
      }
      uncommittedConversationId = nextConversationId;
      final status = await _service.resetConversation(
        conversationId: nextConversationId,
      );
      _conversationIdFuture = Future.value(nextConversationId);
      uncommittedConversationId = null;
      await _deleteCachedAttachments(paths);
      if (!mounted) return;
      _activeContextRef = AiContextRef.normalizeMetadata(widget.contextRef);
      _lastEffectiveMode = null;
      _pendingToolSelection = false;
      _pendingToolOrigin = null;
      _pendingBaziArguments = null;
      _pendingZiweiArguments = null;
      _pendingGuanshaArguments = null;

      _pendingMeihuaArguments = null;
      _pendingChengguArguments = null;
      _pendingHuangdiSijiArguments = null;
      _pendingXiaoliurenArguments = null;
      _pendingYiJingArguments = null;
      _pendingDosageArguments = null;
      _pendingZiWuArguments = null;
      _pendingDreamArguments = null;
      _pendingShoushengDebtArguments = null;
      _pendingSavedChartsArguments = null;
      _pendingHistoryRestore = null;
      _pendingHistoryUserMessages = const [];
      _pendingHistoryUserMessagesTruncated = false;
      setState(() {
        _status = status;
        _messages
          ..clear()
          ..add(const _InterviewMessage(
            text: '我们重新开始。先说说这次最想了解的身体情况。',
            isUser: false,
          ));
        _confirmedDraft = null;
        _imagePath = null;
                _error = null;
      });
    } on PlatformException catch (error) {
      await _handleModelControlFailure(
        errorMessage: error.message ?? '无法重置会话',
        unavailableMessage: '会话重置失败，原生会话已关闭。请重新加载模型后重新开始。',
      );
    } catch (error) {
      await _handleModelControlFailure(
        errorMessage: '无法重置会话：$error',
        unavailableMessage: '会话重置失败，原生会话已关闭。请重新加载模型后重新开始。',
      );
    } finally {
      if (uncommittedConversationId != null) {
        try {
          await _conversationStore.deleteAssistantConversations(
            [uncommittedConversationId],
          );
        } catch (error) {
          debugPrint('[AssistantHistory] 清理未提交的重置会话失败：$error');
        }
      }
      if (mounted) setState(() => _modelControlBusy = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _aiRuntimeAccessCoordinator?.removeListener(_handleAiRuntimeAccessChanged);
    _cloudReasoningAppRuntime?.dispose();
    _cloudEmbeddingAppRetrieval?.dispose();
    _inputController.dispose();
    if (_ownsScrollController) _scrollController.dispose();
    super.dispose();
  }

  Widget _buildTcmLearningDisclaimer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 17,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '辨病辨证由 App 现有规则执行；诊断依据来自本地知识库。AI 结合已校验结果解释病机、治法、方剂配伍和针灸思路。'
              '如出现胸痛、明显呼吸困难、意识不清、抽搐或大量出血等急重症表现，请立即拨打120或前往急诊。',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AppType.caption,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ready = _localRuntimeReady;
    final textReady = _textRuntimeReady;
    final cloudTextCannotSendTools =
        _cloudTextSelected && _assistantMode == AssistantMode.tools;
    final cloudMediaAttachmentReady =
        _imagePath != null && _cloudImageRuntimeReady;
    final cloudTextHasAttachment = _cloudTextSelected &&
        _imagePath != null &&
        !cloudMediaAttachmentReady;
    final showTcmLearningDisclaimer =
        _assistantMode == AssistantMode.consultation ||
        _lastEffectiveMode == AssistantMode.consultation ||
        _tcmInterviewController != null;
    // 键盘弹出时收起顶部模型/模式/角色说明，把空间让给对话。
    // ColorOS 不一定 resize 窗口，但 MediaQuery.viewInsets 走 WindowInsets.Type.ime()
    // 现代 API，键盘可见时 bottom>0 可靠。
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return AdaptiveSinglePane(
      preferredAnchorPoint: widget.preferredAnchorPoint,
      child: Scaffold(
      // 交由外层 AdaptiveHomeNavigation 的 Scaffold 统一处理键盘 inset；
      // 这里再 resize 会与外层叠加（ColorOS 下双重应用把 body 压到 ~0，
      // 输入框被挤到顶部、对话区变空白）。
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(widget.contextualTitle == null
            ? '研纪 AI 助手'
            : '问 AI · ${widget.contextualTitle}'),
        actions: [
          if (_tcmInterviewController != null)
            IconButton(
              tooltip: '问诊证据',
              onPressed: _sending ? null : _showZangFuEvidenceDialog,
              icon: const Icon(Icons.fact_check_outlined),
            ),
          IconButton(
            tooltip: '历史对话',
            onPressed: _attachmentBusy || _modelControlBusy || _sending || _extracting ? null : _openHistory,
            icon: const Icon(Icons.history),
          ),
          if (ready) ...[
            IconButton(
              tooltip: '重新开始对话',
              onPressed: _attachmentBusy || _modelControlBusy || _sending || _extracting ? null : _resetConversation,
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: '释放模型内存',
              onPressed: _attachmentBusy || _modelControlBusy || _sending || _extracting ? null : _releaseModel,
              icon: const Icon(Icons.memory_outlined),
            ),
          ],
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Center(
            child: ConstrainedBox(
              key: const ValueKey('local-ai-content-width'),
              constraints: const BoxConstraints(maxWidth: 640),
              child: SizedBox(
                height: constraints.maxHeight,
                child: Column(
        children: [
          Expanded(
            child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.md),
            children: [
            if (!keyboardVisible) ...[
              _buildModelPanel(context),
              _buildModeSelector(context),
            ],
            if (ready &&
                _confirmedDraft == null &&
                _messages.any((m) => m.isUser) &&
                (_assistantMode == AssistantMode.automatic ||
                    _assistantMode == AssistantMode.consultation))
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _attachmentBusy || _modelControlBusy || _sending || _extracting ? null : _extractSymptoms,
                    icon: _extracting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.fact_check_outlined, size: 18),
                    label: Text(_extracting ? '正在整理自述…' : '整理本次症状'),
                  ),
                ),
              ),
            if (_confirmedDraft != null)
              _buildConfirmedDraftPanel(context),
            ..._messages.map((message) => _InterviewMessageBubble(message: message)),
            if (_sending || _extracting)
              _InterviewMessageBubble(
                message: _InterviewMessage(
                  text: _extracting ? '正在整理本次对话…' : '正在生成回复…',
                  isUser: false,
                ),
              ),
            if (_contextResolutionError != null || _error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                color: scheme.errorContainer,
                child: Text(
                  _contextResolutionError ?? _error!,
                  style: TextStyle(color: scheme.onErrorContainer, fontSize: AppType.caption),
                ),
              ),
          ],
            ),
          ),
          if (showTcmLearningDisclaimer)
            _buildTcmLearningDisclaimer(context),
          SafeArea(
            top: false,
            // 键盘弹出时输入框下沿紧贴键盘上沿：去掉底部安全区与内边距。
            bottom: !keyboardVisible,
            child: Padding(
                padding: EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, keyboardVisible ? 0 : AppSpacing.sm),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_imagePath != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              child: Image.file(
                                File(_imagePath!),
                                width: 52,
                                height: 52,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const Expanded(
                              child: Text(
                                '舌象照片已选。请确认光线自然、对焦清晰、无滤镜。',
                                style: TextStyle(fontSize: AppType.caption, height: 1.4),
                              ),
                            ),
                            IconButton(
                              tooltip: '移除照片',
                              onPressed: _attachmentBusy || _modelControlBusy || _sending ? null : _discardAttachment,
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: '拍摄舌象',
                          onPressed: (ready || _cloudImageRuntimeReady) &&
                                  (!_cloudTextSelected || _cloudImageRuntimeReady) &&
                                  !_attachmentBusy &&
                                  !_modelControlBusy &&
                                  !_sending &&
                                  !_extracting &&
                                  _confirmedDraft == null
                              ? _pickTonguePhoto
                              : null,
                          icon: const Icon(Icons.camera_alt_outlined),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _inputController,
                            minLines: 1,
                            maxLines: 4,
                            enabled: (textReady ||
                                    (_imagePath != null && _cloudImageRuntimeReady)) &&
                                !cloudTextCannotSendTools &&
                                !cloudTextHasAttachment &&
                                !_attachmentBusy &&
                                !_modelControlBusy &&
                                !_sending &&
                                !_extracting &&
                                _confirmedDraft == null,
                            onChanged: (_) => setState(() {}),
                            textInputAction: TextInputAction.newline,
                            // 点击对话区任意处（含消息气泡）收起键盘、退出输入模式。
                            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                            decoration: InputDecoration(
                              hintText: textReady
                                  ? '\u63cf\u8ff0\u4f60\u7684\u60c5\u51b5\u2026'
                                  : _cloudTextSelected
                                      ? '\u4e91\u7aef AI \u6388\u6743\u6216\u603b\u5f00\u5173\u672a\u5f00\u653e'
                                      : '\u8bf7\u5148\u5b89\u88c5\u5e76\u52a0\u8f7d\u672c\u5730\u6a21\u578b',
                              filled: true,
                              fillColor: scheme.surfaceContainerLow,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.md,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        IconButton.filled(
                          tooltip: '发送',
                          onPressed: (textReady || cloudMediaAttachmentReady) &&
                                  !cloudTextCannotSendTools &&
                                  !cloudTextHasAttachment &&
                                  !_attachmentBusy &&
                                  !_modelControlBusy &&
                                  !_sending &&
                                  !_extracting &&
                                  _confirmedDraft == null &&
                                  (_inputController.text.trim().isNotEmpty ||
                                      cloudMediaAttachmentReady ||
                                      (!_cloudTextSelected && _imagePath != null))
                              ? _send
                              : null,
                          icon: const Icon(Icons.arrow_upward),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
                ),
              ),
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _buildSourceTruncationWarning(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: scheme.onTertiaryContainer,
            size: 18,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '记录范围不完整：较早或超长的输入可能未包含在本次整理中。请补充遗漏内容并逐项核对，不要把未显示的信息理解为你没有相关症状。',
              style: TextStyle(
                color: scheme.onTertiaryContainer,
                fontSize: AppType.caption,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildConfirmedDraftPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final draft = _confirmedDraft!;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '已核对的用户自述',
            style: TextStyle(fontSize: AppType.caption, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.xs),
          ...draft.summaryLines.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(line, style: const TextStyle(fontSize: AppType.caption, height: 1.4)),
            ),
          ),
          if (draft.sourceTruncated) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildSourceTruncationWarning(context),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(
            '可将已核对自述带入规则问诊；自由文本不会被自动转换成辨证选项。',
            style: TextStyle(fontSize: AppType.micro, color: scheme.onSurfaceVariant),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: _structuredDiagnosisBusy
                  ? null
                  : _continueWithStructuredDiagnosis,
              icon: _structuredDiagnosisBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.fact_check_outlined),
              label: Text(
                _structuredDiagnosisBusy ? '正在准备问诊…' : '继续规则辨证',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _continueWithStructuredDiagnosis() async {
    final draft = _confirmedDraft;
    if (draft == null || _structuredDiagnosisBusy) return;
    await _startInlineTcmInterview(
      // The button label is not user input. Keep the source used for extraction
      // in the durable task transcript so the rule interview retains its evidence.
      initialUserMessage: draft.sourceText.trim(),
      userContext: draft.summaryLines.join('\n'),
      confirmedTenAnswers: _confirmedTenAnswers,
    );
  }

  Widget _buildModelPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_cloudTextSelected) {
      final cloudReady = _textRuntimeReady;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 19,
              color: cloudReady ? scheme.primary : scheme.error,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '\u5f53\u524d\u6587\u672c\u4efb\u52a1\uff1a\u4e91\u7aef AI',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    cloudReady
                        ? '\u6587\u672c\u56de\u7b54\u5c06\u901a\u8fc7\u73b0\u6709 Gateway \u8c03\u7528\u5df2\u9009\u4f9b\u5e94\u5546\u3002\u6388\u6743\u3001\u51ed\u636e\u3001\u9690\u79c1\u540c\u610f\u548c Token \u95e8\u7981\u4f1a\u5728\u6bcf\u6b21\u8c03\u7528\u65f6\u91cd\u65b0\u6821\u9a8c\u3002'
                        : '\u4e91\u7aef\u8c03\u7528\u672a\u5f00\u653e\u3002\u8bf7\u68c0\u67e5\u4e13\u4e1a\u7248 ai_access \u6388\u6743\u548c\u201c\u4f7f\u7528 AI\u201d\u603b\u5f00\u5173\uff1b\u4e0d\u4f1a\u81ea\u52a8\u5207\u6362\u5230\u672c\u5730\u6a21\u578b\u3002',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '\u91cd\u65b0\u68c0\u67e5\u4e91\u7aef AI \u72b6\u6001',
              onPressed: _checking || _sending
                  ? null
                  : () => _refreshStatus(showProgress: true),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      );
    }
    if (_cloudImageTaskSelected) {
      final cloudMediaReady = _cloudImageRuntimeReady;
      const taskNames = 'Cloud Image';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 19,
              color: cloudMediaReady ? scheme.primary : scheme.error,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('当前附件任务：$taskNames',
                      style: const TextStyle(
                        fontSize: AppType.caption,
                        fontWeight: FontWeight.w600,
                      )),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    cloudMediaReady
                        ? '图片附件将通过已选 Cloud Runtime 处理；授权、凭据、同意与 Token 门禁仍逐次校验。普通文本不会自动转到云端。'
                        : '云端附件不可用：请检查专业版 ai_access 授权与“使用 AI”总开关；不会改走本地模型。',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '重新检查云端附件任务状态',
              onPressed: _checking || _sending
                  ? null
                  : () => _refreshStatus(showProgress: true),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      );
    }
    if (_resolvingTaskSelection && !_checking) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        child: Text(
          '正在读取文本任务模型配置…',
          style: TextStyle(
            fontSize: AppType.caption,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    if (_checking) {
      return const LinearProgressIndicator(minHeight: 2);
    }
    if (_statusUnknown) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.help_outline, size: 18, color: scheme.error),
                const SizedBox(width: AppSpacing.sm),
                const Expanded(
                  child: Text(
                    '无法确认本地模型状态',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '为避免继续使用可能已失效的会话，问诊、模型加载和文件导入暂时停用。请重新检查原生模型状态。',
              style: TextStyle(
                fontSize: AppType.caption,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => _refreshStatus(showProgress: true),
              icon: const Icon(Icons.refresh),
              label: const Text('重新检查状态'),
            ),
          ],
        ),
      );
    }

    final status = _status;
    final ready = status?.ready == true;
    final installed = status?.installed == true;
    final backendLabel = status?.backend.toUpperCase() ?? '';

    final message = ready
        ? 'Gemma 4 E4B 正在运行：$backendLabel。'
        : installed
            ? 'Gemma 4 E4B 已导入，当前未运行。'
            : status?.fileExists == true
                ? 'Gemma 4 E4B 文件校验异常。'
                : 'Gemma 4 E4B 尚未导入。';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            ready ? Icons.memory : Icons.info_outline,
            size: 18,
            color: ready ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: AppType.caption,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('recheck-local-model-status'),
            tooltip: '重新检查状态',
            onPressed: _checking || _sending
                ? null
                : () => _refreshStatus(showProgress: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

class _TcmInterviewMessagePersistenceResult {
  const _TcmInterviewMessagePersistenceResult({
    required this.transcriptMessagesApplicable,
    required this.transcriptMessagesPersisted,
  });

  const _TcmInterviewMessagePersistenceResult.notApplicable()
      : transcriptMessagesApplicable = false,
        transcriptMessagesPersisted = false;

  final bool transcriptMessagesApplicable;
  final bool transcriptMessagesPersisted;
}

class _InterviewMessage {
  final String text;
  final bool isUser;
  /// Retain unverified tool output in the visible timeline without replaying it
  /// as model context or later treating it as an established App result.
  final bool includeInModelContext;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<String> options;
  final ValueChanged<String>? onOptionSelected;
  final List<String> sourceIds;
  final ValueChanged<String>? onSourceTap;
  final String? knowledgeStatus;
  /// Fixed user-facing notice shown when Native history budget could not carry
  /// the full prior history for this turn; never contains user content.
  final String? contextBoundaryNotice;
  final DiagnosisResult? diagnosisResult;
  final VoidCallback? onBookmark;
  final VoidCallback? onShare;
  final VoidCallback? onCopyPrescription;

  const _InterviewMessage({
    required this.text,
    required this.isUser,
    this.includeInModelContext = true,
    this.actionLabel,
    this.onAction,
    this.options = const [],
    this.onOptionSelected,
    this.sourceIds = const [],
    this.onSourceTap,
    this.knowledgeStatus,
    this.contextBoundaryNotice,
    this.diagnosisResult,
    this.onBookmark,
    this.onShare,
    this.onCopyPrescription,
  });
}

bool _isNavigableKnowledgeSourceId(String sourceId) {
  final kind = sourceId.split(':').first;
  return const {
    'assistant-tool-invocation',
    'formula',
    'herb',
    'acupoint',
    'acupuncture',
    'medical_case',
    'neijing',
    'neijing-reading',
    'bencao',
    'bencao-reading',
    'shanghan',
    'jingui',
    'guji',
    'zhenjiu',
    'zhenjiu-reading',
    'yijing-reading',
    'minggua-reading',
  }.contains(kind);
}

String _knowledgeSourceLabel(String sourceId) {
  final parts = sourceId.split(':');
  final kind = parts.isEmpty ? '' : parts.first;
  final value = parts.length > 1 ? parts.sublist(1).join(':') : '';
  return switch (kind) {
    'assistant-tool-invocation' => 'App 工具执行结果',
    'formula' => _formulaKnowledgeLabel(value),
    'herb' => '本草：$value',
    'acupoint' => '穴位资料',
    'acupuncture' => '针灸处方资料',
    'medical_case' => '医案资料（App 整理）',
    'neijing' || 'neijing-reading' => '《黄帝内经》学习资料',
    'shanghan' => '《伤寒论》学习资料',
    'jingui' => '《金匮要略》学习资料',
    'guji' => '古籍原文资料',
    'zhenjiu' || 'zhenjiu-reading' => '针灸学习资料',
    'bencao' || 'bencao-reading' => '本草学习资料',
    'yijing-reading' => '易学学习资料',
    'minggua-reading' => '命卦学习资料',
    _ => '本轮检索资料',
  };
}

String _formulaKnowledgeLabel(String formulaId) {
  for (final formula in FormulaRepository.getAll()) {
    if (formula.id == formulaId) return '方剂：${formula.name}';
  }
  return '方剂资料';
}

class _InterviewMessageBubble extends StatelessWidget {
  final _InterviewMessage message;

  const _InterviewMessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final retrievedSourceIds = message.sourceIds
        .where(_isNavigableKnowledgeSourceId)
        .toSet()
        .toList(growable: false);
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final bubbleMaxWidth = availableWidth.isFinite
            ? availableWidth * 0.94
            : MediaQuery.sizeOf(context).width * 0.94;
        return Align(
          alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: message.isUser
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.isUser)
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontSize: AppType.body,
                      height: 1.55,
                    ),
                  )
                else ...[
                  if (message.contextBoundaryNotice != null) ...[
                    Container(
                      key: const ValueKey('assistant-context-boundary-notice'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              message.contextBoundaryNotice!,
                              style: TextStyle(
                                fontSize: AppType.caption,
                                height: 1.4,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  MarkdownBody(
                    data: message.text,
                    selectable: true,
                    softLineBreak: true,
                    styleSheet:
                        MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                      p: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AppType.body,
                        height: 1.55,
                      ),
                      strong: TextStyle(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                      em: TextStyle(
                        color: scheme.onSurface,
                        fontStyle: FontStyle.italic,
                      ),
                      code: TextStyle(
                        color: scheme.onSurface,
                        fontFamily: 'monospace',
                        fontSize: AppType.body,
                      ),
                    ),
                  ),
                ],
                if (retrievedSourceIds.isNotEmpty &&
                    message.onSourceTap != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Material(
                    color: scheme.surfaceContainerLow,
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(
                        left: AppSpacing.xs,
                        right: AppSpacing.xs,
                        bottom: AppSpacing.xs,
                      ),
                      leading: const Icon(Icons.menu_book_outlined, size: 19),
                      title: const Text(
                        '本轮检索资料',
                        style: TextStyle(fontSize: AppType.caption),
                      ),
                      subtitle: const Text(
                        '点击查看本轮本地资料来源',
                        style: TextStyle(fontSize: AppType.micro),
                      ),
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: retrievedSourceIds
                              .map((sourceId) => ActionChip(
                                    avatar: const Icon(Icons.open_in_new, size: 14),
                                    label: Text(_knowledgeSourceLabel(sourceId)),
                                    onPressed: () => message.onSourceTap!(sourceId),
                                  ))
                              .toList(growable: false),
                        ),
                      ],
                    ),
                  ),
                ],
                if (message.options.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: message.options.map((option) => ActionChip(
                      label: Text(option),
                      onPressed: message.onOptionSelected == null
                          ? null
                          : () => message.onOptionSelected!(option),
                    )).toList(),
                  ),
                ],
                if (message.diagnosisResult != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.bookmark_add_outlined, size: 16),
                        label: const Text('收藏辨证结果'),
                        onPressed: message.onBookmark,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.share_outlined, size: 16),
                        label: const Text('分享辨证结果'),
                        onPressed: message.onShare,
                      ),
                      if (message.diagnosisResult!.prescription != null)
                        ActionChip(
                          avatar: const Icon(Icons.content_copy, size: 16),
                          label: const Text('复制处方'),
                          onPressed: message.onCopyPrescription,
                        ),
                    ],
                  ),
                ],
                if (message.actionLabel != null && message.onAction != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: message.onAction,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(message.actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Blocks the first route-pop attempt long enough to translate a null/back
/// exit into a typed cancellation, while preserving non-null results returned
/// by legacy tool pages. A second pop is issued only after PopScope rebuilds
/// with canPop=true; calling Navigator.pop from inside a blocked callback would
/// otherwise be blocked by the same PopScope again.
class _AssistantToolRouteGuard extends StatefulWidget {
  const _AssistantToolRouteGuard({
    required this.child,
    required this.cancellationResult,
  });

  final Widget child;
  final AssistantToolResult cancellationResult;

  @override
  State<_AssistantToolRouteGuard> createState() =>
      _AssistantToolRouteGuardState();
}

class _AssistantToolRouteGuardState extends State<_AssistantToolRouteGuard> {
  bool _allowPop = false;
  bool _popScheduled = false;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _popScheduled) return;
        _popScheduled = true;
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).pop(
            result ?? widget.cancellationResult,
          );
        });
      },
      child: widget.child,
    );
  }
}
