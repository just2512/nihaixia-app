'explicit Cloud Image task sends the selected image bytes through the media runtime',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _NotReadyTextSendService();
      final attachmentDirectory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cloud-image-callsite-'),
      );
      if (attachmentDirectory == null) {
        throw StateError('TEST_ATTACHMENT_DIRECTORY_CREATE_FAILED');
      }
      final attachmentStore = LocalAiAttachmentStore(
        directoryProvider: () async => attachmentDirectory,
      );
      final fixturePath = attachmentDirectory.path + '/picked-image.png';
      AiCloudImageRequest? receivedRequest;
      final selectedTasks = <AiTaskKind>[];

      try {
        final fixtureBytes = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(
            recorder,
            const ui.Rect.fromLTWH(0, 0, 480, 480),
          );
          canvas.drawRect(
            const ui.Rect.fromLTWH(0, 0, 480, 480),
            ui.Paint()..color = const ui.Color(0xFF808080),
          );
          final picture = recorder.endRecording();
          try {
            final image = await picture.toImage(480, 480);
            try {
              final data = await image.toByteData(format: ui.ImageByteFormat.png);
              if (data == null) throw StateError('TEST_PNG_ENCODE_FAILED');
              return data.buffer.asUint8List();
            } finally {
              image.dispose();
            }
          } finally {
            picture.dispose();
          }
        });
        if (fixtureBytes == null) throw StateError('TEST_PNG_FIXTURE_FAILED');
        await tester.runAsync(() => File(fixturePath).writeAsBytes(fixtureBytes));

        await tester.pumpWidget(MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            audioRecorder: _NoopLocalAiAudioRecorder(),
            imagePicker: _RecoveredLocalAiImagePicker(fixturePath),
            attachmentStore: attachmentStore,
            testCloudTextSelection: false,
            testCloudMediaTaskSelection: (taskKind) async {
              selectedTasks.add(taskKind);
              return taskKind == AiTaskKind.imageUnderstanding;
            },
            testCloudImageAttachmentDispatcher: (request) async {
              receivedRequest = request;
              return const AiCloudImageResponse(content: '云端照片描述结果');
            },
          ),
        ));
        await tester.pumpAndSettle();
        for (var attempt = 0;
            attempt < 10 && selectedTasks.toSet().length < 2;
            attempt++) {
          await tester.pump();
        }
        expect(
          selectedTasks.toSet(),
          containsAll({
            AiTaskKind.imageUnderstanding,
            AiTaskKind.audioUnderstanding,
          }),
        );

        var recoveredFiles = <File>[];
        for (var attempt = 0;
            attempt < 100 &&
                (recoveredFiles.isEmpty ||
                    find.byTooltip('移除照片').evaluate().isEmpty);
            attempt++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          recoveredFiles = await tester.runAsync(attachmentStore.listOwnedFiles) ?? <File>[];
        }
        await _pumpUntilFound(tester, find.byTooltip('移除照片'));
        await tester.enterText(
          find.byType(TextField).first,
          '请描述照片中可见的内容',
        );
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField).first).enabled,
          isTrue,
        );
        expect(
          tester.widget<IconButton>(find.byTooltip('发送')).onPressed,
          isNotNull,
        );
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        expect(selectedTasks, contains(AiTaskKind.imageUnderstanding));
        expect(selectedTasks, contains(AiTaskKind.audioUnderstanding),
            reason: 'refresh resolves both independent media task slots');
        expect(service.statusCalls, greaterThan(0));
        expect(selectedTasks.length, greaterThanOrEqualTo(3),
            reason: 'the send path re-reads the explicit Image task selection');
        expect(receivedRequest, isNotNull);
        expect(receivedRequest!.prompt, '请描述照片中可见的内容');
        expect(receivedRequest!.mimeType, 'image/png');
        expect(receivedRequest!.bytes, fixtureBytes);
        expect(service.sentTexts, isEmpty);
        expect(service.sentAttachmentPaths, isEmpty);
        expect(find.text('云端照片描述结果'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await attachmentStore.clearAll();
          if (await attachmentDirectory.exists()) {
            await attachmentDirectory.delete(recursive: true);
          }
        });
      }
    },
  );
  testWidgets(
    'explicit Cloud Audio task rejects prompt text and dispatches only the WAV recording',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _NotReadyTextSendService();
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cloud-audio-widget-'),
      );
      if (directory == null) {
        throw StateError('TEST_AUDIO_DIRECTORY_CREATE_FAILED');
      }
      final audioPath = directory.path + '/recording.wav';
      final wavBytes = Uint8List(46);
      final wave = ByteData.view(wavBytes.buffer);
      wavBytes.setRange(0, 4, ascii.encode('RIFF'));
      wave.setUint32(4, 38, Endian.little);
      wavBytes.setRange(8, 12, ascii.encode('WAVE'));
      wavBytes.setRange(12, 16, ascii.encode('fmt '));
      wave.setUint32(16, 16, Endian.little);
      wave.setUint16(20, 1, Endian.little);
      wave.setUint16(22, 1, Endian.little);
      wave.setUint32(24, 16000, Endian.little);
      wave.setUint32(28, 32000, Endian.little);
      wave.setUint16(32, 2, Endian.little);
      wave.setUint16(34, 16, Endian.little);
      wavBytes.setRange(36, 40, ascii.encode('data'));
      wave.setUint32(40, 2, Endian.little);
      wave.setUint16(44, 0, Endian.little);
      await tester.runAsync(() => File(audioPath).writeAsBytes(wavBytes));
      final recorder = _FailOnceStopRecorder(failFirstStop: false);
      final attachmentStore = _FakeRecordingAttachmentStore(audioPath);
      AiCloudAudioRequest? receivedRequest;
      var dispatchCount = 0;
      final selectedTasks = <AiTaskKind>[];

      try {
        await tester.pumpWidget(MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            audioRecorder: recorder,
            recordingFileInspector: _ValidRecordingFileInspector(),
            attachmentStore: attachmentStore,
            testCloudTextSelection: false,
            testCloudMediaTaskSelection: (taskKind) async {
              selectedTasks.add(taskKind);
              return taskKind == AiTaskKind.audioUnderstanding;
            },
            testCloudAudioAttachmentDispatcher: (request) async {
              dispatchCount++;
              receivedRequest = request;
              return const AiCloudAudioResponse(content: '云端录音转写结果');
            },
          ),
        ));
        await tester.pumpAndSettle();
        for (var attempt = 0;
            attempt < 10 && selectedTasks.toSet().length < 2;
            attempt++) {
          await tester.pump();
        }
        expect(
          selectedTasks.toSet(),
          containsAll({
            AiTaskKind.imageUnderstanding,
            AiTaskKind.audioUnderstanding,
          }),
        );
        expect(service.statusCalls, greaterThan(0));
        await tester.tap(find.byTooltip('录制语音（最长 30 秒）'));
        await _pumpUntilFound(tester, find.byTooltip('停止录音'));
        await tester.tap(find.byTooltip('停止录音'));
        await _pumpUntilFound(tester, find.text('语音已录制（最长 30 秒），发送前可移除。'));

        await tester.enterText(find.byType(TextField).first, '请转写这段录音');
        await tester.pump();
        final audioComposer = tester.widget<TextField>(find.byType(TextField).first);
        expect(audioComposer.enabled, isTrue);
        expect(audioComposer.controller?.text, '请转写这段录音');
        expect(
          tester.widget<IconButton>(find.byTooltip('发送')).onPressed,
          isNotNull,
        );
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
        expect(selectedTasks.length, greaterThanOrEqualTo(3),
            reason: 'the send path re-reads the explicit Audio task selection');
        expect(dispatchCount, 0);
        expect(service.sentAttachmentPaths, isEmpty);
        expect(find.textContaining('云端附件任务失败'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '');
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
        expect(dispatchCount, 1);
        expect(receivedRequest, isNotNull);
        expect(receivedRequest!.mimeType, AiCloudAudioRequest.wavMimeType);
        expect(receivedRequest!.bytes, wavBytes);
        expect(service.sentAttachmentPaths, isEmpty);
        expect(find.text('云端录音转写结果'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        });
      }
    },
  );
}
