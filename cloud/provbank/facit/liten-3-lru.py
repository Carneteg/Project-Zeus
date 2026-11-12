from collections import OrderedDict


class Cache:
    def __init__(self, storlek):
        if storlek < 1:
            raise ValueError("storlek måste vara minst 1")
        self._storlek = storlek
        self._data = OrderedDict()

    def hamta(self, nyckel, standard=None):
        if nyckel not in self._data:
            return standard
        self._data.move_to_end(nyckel)
        return self._data[nyckel]

    def satt(self, nyckel, varde):
        self._data[nyckel] = varde
        self._data.move_to_end(nyckel)
        if len(self._data) > self._storlek:
            self._data.popitem(last=False)

    def __len__(self):
        return len(self._data)

    def __contains__(self, nyckel):
        return nyckel in self._data
