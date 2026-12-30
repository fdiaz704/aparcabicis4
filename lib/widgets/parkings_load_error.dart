// lib/widgets/parkings_load_error.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aparcabicis4/l10n/l10n.dart';
import '../providers/parkings_provider.dart';
import '../utils/constants.dart';

/// Aviso de que los aparcamientos no se han podido cargar, con «Reintentar».
///
/// Se enseña en la lista y sobre el mapa cuando la carga ha fallado y no hay
/// nada que mostrar; sin él, la pantalla vacía parecía un filtro sin
/// resultados.
class ParkingsLoadError extends StatefulWidget {
  const ParkingsLoadError({super.key});

  @override
  State<ParkingsLoadError> createState() => _ParkingsLoadErrorState();
}

class _ParkingsLoadErrorState extends State<ParkingsLoadError> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await context.read<ParkingsProvider>().refresh();
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off, size: AppSpacing.xxl, color: Colors.grey[500]),
          const SizedBox(height: AppSpacing.md),
          Text(
            context.l10n.parkingsLoadErrorTitle,
            style: AppTextStyles.heading3.copyWith(color: Colors.grey[700]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.l10n.parkingsLoadErrorSubtitle,
            style: AppTextStyles.bodySmall.copyWith(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton(
            onPressed: _retrying ? null : _retry,
            child: Text(context.l10n.parkingsLoadErrorRetry),
          ),
        ],
      ),
    );
  }
}
