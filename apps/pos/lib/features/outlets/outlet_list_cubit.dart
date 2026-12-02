import 'package:flutter_bloc/flutter_bloc.dart';

import 'outlet_repository.dart';

enum OutletListStatus { loading, loaded, error }

class OutletListState {
  const OutletListState({this.status = OutletListStatus.loading, this.outlets = const []});

  final OutletListStatus status;
  final List<Outlet> outlets;
}

class OutletListCubit extends Cubit<OutletListState> {
  OutletListCubit({required OutletRepository repository})
      : _repository = repository,
        super(const OutletListState());

  final OutletRepository _repository;

  Future<void> load() async {
    emit(const OutletListState(status: OutletListStatus.loading));
    try {
      final outlets = await _repository.fetchOutlets();
      emit(OutletListState(status: OutletListStatus.loaded, outlets: outlets));
    } on OutletLoadException {
      emit(const OutletListState(status: OutletListStatus.error));
    }
  }
}
