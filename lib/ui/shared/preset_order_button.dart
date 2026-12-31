import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/daos/transaction_presets_dao.dart';
import '../../features/settings/providers.dart';
import 'bulk_manage_button.dart';

class PresetOrderButton extends ConsumerWidget {
  const PresetOrderButton({super.key, required this.items});

  final List<TransactionPresetListItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.length < 2 ||
        ref.watch(bulkSelectionProvider(BulkEntity.presets)) != null) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.swap_vert),
        label: const Text('순서 변경'),
        onPressed: () async {
          final saved = await showDialog<bool>(
            context: context,
            builder: (_) => _OrderDialog(items: items),
          );
          if (saved == true && context.mounted) refreshTransactionPresets(ref);
        },
      ),
    );
  }
}

class _OrderDialog extends StatefulWidget {
  const _OrderDialog({required this.items});
  final List<TransactionPresetListItem> items;

  @override
  State<_OrderDialog> createState() => _OrderDialogState();
}

class _OrderDialogState extends State<_OrderDialog> {
  late final _draft = List.of(widget.items);
  bool _saving = false;
  bool _failed = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await savePresetOrder(_draft);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('프리셋 순서 변경'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        content: SizedBox(
          width: 460,
          height: (_draft.length * 76.0).clamp(152.0, 420.0),
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: _draft.length,
            onReorder: (from, to) {
              if (_saving) return;
              setState(() {
                final item = _draft.removeAt(from);
                _draft.insert(to > from ? to - 1 : to, item);
              });
            },
            itemBuilder: (_, index) {
              final item = _draft[index];
              return ListTile(
                key: ValueKey(item.preset.uuid),
                title: Text(
                  item.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(formatKRW(item.preset.amount)),
                trailing: ReorderableDragStartListener(
                  enabled: !_saving,
                  index: index,
                  child: const MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox.square(
                      dimension: 48,
                      child: Icon(Icons.drag_handle, semanticLabel: '드래그하여 이동'),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          if (_failed) const Text('저장하지 못했습니다. 다시 시도해주세요.'),
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('저장'),
          ),
        ],
      ),
    );
  }
}
