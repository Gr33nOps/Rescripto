import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/workflow_definition.dart';
import '../../services/workflows/workflow_registry.dart';
import '../workflow_run_screen.dart';
import 'workflow_editor_screen.dart';
import '../../widgets/page_parts.dart';

/// Saved workflows: tap to run, edit icon to change its steps, add new.
class WorkflowListScreen extends StatelessWidget {
  const WorkflowListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final workflows = context.watch<WorkflowRegistry>().workflows;

    return Scaffold(
      appBar: AppBar(title: const Text('Workflows')),
      floatingActionButton: Semantics(
        identifier: 'workflow_list_add',
        child: FloatingActionButton.extended(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const WorkflowEditorScreen()),
          ),
          icon: const Icon(Icons.add),
          label: const Text('New workflow'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            const PageNote(
              'A workflow runs rewrite steps in order, feeding each result '
              'into the next. Only the final result is saved to history.',
            ),
            if (workflows.isEmpty)
              const EmptyMessage(
                title: 'No workflows yet',
                text:
                    'Run several rewrites in a row, such as Professional and '
                    'then Concise.',
              )
            else
              RowGroup(
                children: [
                  for (final workflow in workflows)
                    _WorkflowTile(workflow: workflow),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkflowTile extends StatelessWidget {
  const _WorkflowTile({required this.workflow});

  final WorkflowDefinition workflow;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: 'workflow_list_item_${workflow.id}',
      child: ListTile(
        title: Text(workflow.name),
        subtitle: Text(
          '${workflow.steps.length} step${workflow.steps.length == 1 ? '' : 's'}',
        ),
        trailing: Semantics(
          identifier: 'workflow_list_edit_${workflow.id}',
          child: IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => WorkflowEditorScreen(existing: workflow),
              ),
            ),
          ),
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WorkflowRunScreen(workflow: workflow),
          ),
        ),
      ),
    );
  }
}
