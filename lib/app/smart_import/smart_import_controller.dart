import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../data/backup_service.dart';
import '../../data/life_repository.dart';
import '../../data/smart_import/import_draft_store.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_draft.dart';
import '../../domain/smart_import/import_plan.dart';

enum ImportDraftStage { empty, editing, needsReview, applying, completed }

class ImportDraftView {
  const ImportDraftView(this.stage, {this.draft, this.plan, this.receipt});

  final ImportDraftStage stage;
  final ImportDraft? draft;
  final ImportPlan? plan;
  final ImportCommitReceipt? receipt;
}

/// Issued only after a current draft has been reviewed against live data.
class ImportConfirmation {
  const ImportConfirmation._(
    this.draftId,
    this.revision,
    this.generation,
    this.plan,
  );

  final String draftId;
  final int revision;
  final String generation;
  final ImportPlan plan;
}

class ImportApplyResult {
  const ImportApplyResult(
    this.receipt, {
    required this.replayed,
    this.refreshPending = false,
    this.cleanupPending = false,
  });

  final ImportCommitReceipt receipt;
  final bool replayed;
  final bool refreshPending;
  final bool cleanupPending;
}

/// One profile-local coordinator for List, Calendar and all draft editors.
class SmartImportController {
  SmartImportController({
    required this._repository,
    required this._backup,
    required this._refreshAfterCommit,
  }) : _store = ImportDraftStore(_backup.databaseFile.parent);

  final LifeRepository _repository;
  final BackupService _backup;
  final ImportDraftStore _store;
  final Future<void> Function() _refreshAfterCommit;
  final _updates = StreamController<ImportDraftView>.broadcast();
  bool _disposed = false;
  ImportDraftView _current = const ImportDraftView(ImportDraftStage.empty);

  ImportDraftView get current => _current;
  Stream<ImportDraftView> get updates => _updates.stream;

  Future<ImportDraftView> open<Input>(
    ImportSourceAdapter<Input> adapter,
    Input input,
  ) async => create(await adapter.read(input));

  Future<ImportDraftView> create(
    ImportDocument document, {
    void Function()? requireAccess,
  }) => _store.withLock((storage) async {
    final previous = await storage.read();
    if (previous.draft != null) {
      throw StateError('An import draft is already active');
    }
    final resolved = await _repository.resolvePriorImportMatches(document);
    final draft = ImportDraft(
      id: const Uuid().v4(),
      generation: await _backup.importReviewGeneration(),
      content: ImportContent(
        document,
        destinations: resolved.destinations,
        excluded: resolved.excluded,
      ),
    );
    await storage.write(previous, draft, requireAccess: requireAccess);
    return _publishEditing(draft);
  });

  Future<ImportDraftView> recover() => _store.withLock((storage) async {
    final checkpoint = await storage.read();
    final draft = checkpoint.draft;
    if (draft == null) {
      return _publish(const ImportDraftView(ImportDraftStage.empty));
    }
    final receipt = await _matchingReceipt(draft);
    if (receipt != null) return _publishCompleted(receipt);
    if (draft.attemptDigest != null ||
        draft.generation != await _backup.importReviewGeneration()) {
      return _publish(
        ImportDraftView(ImportDraftStage.needsReview, draft: draft),
      );
    }
    return _publishEditing(draft);
  });

  /// Reconcile an uncommitted/uncertain checkpoint with explicit user review.
  /// A restore rebases the content as a new draft identity.
  Future<ImportDraftView> resumeForReview({
    bool recoverPrevious = false,
    void Function()? requireAccess,
  }) => _store.withLock((storage) async {
    final checkpoint = await storage.read(allowPrevious: recoverPrevious);
    final draft = checkpoint.draft;
    if (draft == null) {
      return _publish(const ImportDraftView(ImportDraftStage.empty));
    }
    final receipt = await _matchingReceipt(draft);
    if (receipt != null) return _publishCompleted(receipt);
    final recovered = draft.reviewAgain(
      await _backup.importReviewGeneration(),
      newId: const Uuid().v4(),
    );
    await storage.write(checkpoint, recovered, requireAccess: requireAccess);
    return _publishEditing(recovered);
  });

  Future<ImportDraftView> edit(
    int expectedRevision,
    void Function(ImportDraftEdits) change, {
    void Function()? requireAccess,
  }) => _edit(expectedRevision, (draft) => draft.edit(change), requireAccess);

  Future<ImportDraftView> undo(
    int expectedRevision, {
    void Function()? requireAccess,
  }) => _edit(expectedRevision, (draft) => draft.undoEdit(), requireAccess);

  Future<ImportDraftView> redo(
    int expectedRevision, {
    void Function()? requireAccess,
  }) => _edit(expectedRevision, (draft) => draft.redoEdit(), requireAccess);

  Future<ImportDraftView> _edit(
    int expectedRevision,
    ImportDraft Function(ImportDraft) change,
    void Function()? requireAccess,
  ) => _store.withLock((storage) async {
    final checkpoint = await storage.read();
    final draft = await _editable(checkpoint, expectedRevision);
    requireAccess?.call();
    final updated = change(draft);
    if (!identical(updated, draft)) {
      await storage.write(checkpoint, updated, requireAccess: requireAccess);
    }
    return _publishEditing(updated);
  });

  Future<ImportDraft> _editable(
    ImportCheckpoint checkpoint,
    int expectedRevision,
  ) async {
    final draft = checkpoint.draft;
    if (draft == null ||
        draft.id != _current.draft?.id ||
        draft.revision != expectedRevision ||
        draft.attemptDigest != null ||
        draft.generation != await _backup.importReviewGeneration()) {
      throw const ImportApplyRejected('draft.stale_or_requires_review');
    }
    return draft;
  }

  Future<ImportCalendarContext> readExisting(ImportDayRange range) =>
      _repository.readImportCalendar(range);

  Future<ImportConfirmation> review(int expectedRevision) =>
      _store.withLock((storage) async {
        final draft = await _editable(await storage.read(), expectedRevision);
        final plan = await _repository.reviewImport(draft.content);
        _publish(
          ImportDraftView(ImportDraftStage.editing, draft: draft, plan: plan),
        );
        return ImportConfirmation._(
          draft.id,
          draft.revision,
          draft.generation,
          plan,
        );
      });

  Future<ImportApplyResult> confirm(
    ImportConfirmation confirmation, {
    void Function()? requireAccess,
  }) => _store.withLock((storage) async {
    requireAccess?.call();
    final checkpoint = await storage.read();
    final previousReceipt = await _repository.readImportReceipt(
      confirmation.draftId,
    );
    if (previousReceipt != null) {
      if (previousReceipt.planDigest != confirmation.plan.digest) {
        throw const ImportApplyRejected('confirm.draft_already_applied');
      }
      final cleanupPending =
          checkpoint.draft?.id == confirmation.draftId &&
          !await _cleanup(storage, checkpoint);
      if (_current.draft?.id == confirmation.draftId) {
        _publishCompleted(previousReceipt);
      }
      return ImportApplyResult(
        previousReceipt,
        replayed: true,
        cleanupPending: cleanupPending,
      );
    }
    final draft = await _editable(checkpoint, confirmation.revision);
    if (!confirmation.plan.canApply ||
        confirmation.draftId != draft.id ||
        confirmation.generation != draft.generation) {
      throw const ImportApplyRejected('confirm.stale_or_invalid');
    }
    requireAccess?.call();
    final attempted = draft.markAttempt(confirmation.plan.digest);
    final pending = await storage.write(
      checkpoint,
      attempted,
      requireAccess: requireAccess,
    );
    _publish(ImportDraftView(ImportDraftStage.applying, draft: attempted));
    late final ({ImportCommitReceipt receipt, bool replayed}) committed;
    try {
      committed = await _backup.withRestoreFence(() async {
        if (await _backup.importReviewGeneration() != draft.generation) {
          throw const ImportApplyRejected('confirm.restore_changed');
        }
        return _repository.commitConfirmedImport(
          draft.id,
          confirmation.plan.digest,
          draft.content,
          requireAccess: requireAccess,
        );
      });
    } catch (_) {
      _publish(ImportDraftView(ImportDraftStage.needsReview, draft: attempted));
      rethrow;
    }
    final cleaned = await _cleanup(storage, pending);
    _publishCompleted(committed.receipt);
    var refreshPending = false;
    if (!committed.replayed) {
      try {
        await _refreshAfterCommit();
      } catch (_) {
        refreshPending = true;
      }
    }
    return ImportApplyResult(
      committed.receipt,
      replayed: committed.replayed,
      refreshPending: refreshPending,
      cleanupPending: !cleaned,
    );
  });

  Future<void> discard({void Function()? requireAccess}) => _store.withLock((
    storage,
  ) async {
    final checkpoint = await storage.read();
    final draft = checkpoint.draft;
    final expected = _current.draft;
    if (draft != null &&
        !(draft.id == expected?.id && draft.revision == expected?.revision) &&
        draft.id != _current.receipt?.draftId) {
      throw const ImportApplyRejected('draft.stale_or_requires_review');
    }
    final cleared = await storage.write(
      checkpoint,
      null,
      requireAccess: requireAccess,
    );
    _publish(const ImportDraftView(ImportDraftStage.empty));
    await storage.pruneAfterDiscard(cleared);
  });

  Future<void> discardDamaged({void Function()? requireAccess}) =>
      _store.withLock((storage) async {
        try {
          await storage.read();
        } on ImportDraftDamaged {
          ImportCheckpoint? previous;
          try {
            previous = await storage.read(allowPrevious: true);
          } on ImportDraftDamaged {
            // Neither slot has a validated checkpoint.
          }
          if (previous == null) {
            await storage.discardDamaged(requireAccess: requireAccess);
          } else {
            final cleared = await storage.write(
              previous,
              null,
              requireAccess: requireAccess,
            );
            await storage.pruneAfterDiscard(cleared);
          }
          _publish(const ImportDraftView(ImportDraftStage.empty));
          return;
        }
        throw StateError('The current import draft is readable');
      });

  /// Retry only the usual application refresh after a confirmed database commit.
  Future<void> refreshCommitted(ImportCommitReceipt receipt) async {
    final retained = await _repository.readImportReceipt(receipt.draftId);
    if (retained?.planDigest != receipt.planDigest) {
      throw const ImportApplyRejected('confirm.receipt_unavailable');
    }
    await _refreshAfterCommit();
  }

  Future<List<ImportHistoryEntry>> listHistory() =>
      _repository.listImportHistory();

  Future<ImportRollbackPreview> previewRollback(
    String draftId, {
    Set<String>? selectedLocalIds,
  }) => _repository.previewImportRollback(
    draftId,
    selectedLocalIds: selectedLocalIds,
  );

  Future<ImportRollbackPreview> previewRemoveByFile(ImportDocument document) =>
      _repository.previewRemoveImportByFile(document);

  Future<ImportRollbackResult> commitRollback(
    ImportRollbackPreview preview, {
    Set<String>? selectedLocalIds,
    Set<String>? confirmedProtectedLocalIds,
    void Function()? requireAccess,
  }) async {
    final result = await _repository.commitImportRollback(
      preview,
      selectedLocalIds: selectedLocalIds,
      confirmedProtectedLocalIds: confirmedProtectedLocalIds,
      requireAccess: requireAccess,
    );
    if (result.removedCount > 0) {
      await _refreshAfterCommit();
    }
    return result;
  }

  Future<ImportCommitReceipt?> _matchingReceipt(ImportDraft draft) async {
    final receipt = await _repository.readImportReceipt(draft.id);
    if (receipt != null &&
        draft.attemptDigest != null &&
        receipt.planDigest != draft.attemptDigest) {
      throw const ImportApplyRejected('confirm.draft_already_applied');
    }
    return receipt;
  }

  Future<bool> _cleanup(
    ImportDraftStorage storage,
    ImportCheckpoint checkpoint,
  ) async {
    try {
      final cleared = await storage.write(checkpoint, null);
      await storage.pruneAfterDiscard(cleared);
      return true;
    } catch (_) {
      return false;
    }
  }

  ImportDraftView _publishEditing(ImportDraft draft) => _publish(
    ImportDraftView(
      ImportDraftStage.editing,
      draft: draft,
      plan: ImportValidator.plan(draft.content),
    ),
  );

  ImportDraftView _publishCompleted(ImportCommitReceipt receipt) =>
      _publish(ImportDraftView(ImportDraftStage.completed, receipt: receipt));

  ImportDraftView _publish(ImportDraftView view) {
    _current = view;
    if (!_disposed) _updates.add(view);
    return view;
  }

  Future<void> dispose() {
    _disposed = true;
    return _updates.close();
  }
}
