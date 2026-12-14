export function filterCatalog(rows: any[], text: string, category: string, availability: string) {
  const normalize = (value: string) =>
    value
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLocaleLowerCase('es');
  const query = normalize(text.trim());
  return rows.filter(
    (row) =>
      (!query || normalize(row.name + ' ' + row.description).includes(query)) &&
      (!category || row.category === category) &&
      (availability === 'all' ||
        (availability === 'available'
          ? row.available && row.stock > 0
          : availability === 'paused'
            ? !row.available
            : row.stock === 0)),
  );
}

export function duplicateProduct(item: any, uuid: () => string) {
  return {
    ...item,
    name: item.name + ' (copia)',
    stock: 0,
    available: false,
    modifiers: item.modifiers.map((m: any) => ({ ...m, id: uuid() })),
  };
}

export function upsertOption(rows: any[], editingId: string, option: any, uuid: () => string) {
  const group = option.group.trim(),
    name = option.name.trim();
  if (
    !group ||
    !name ||
    !Number.isFinite(option.price) ||
    option.price < 0 ||
    !Number.isInteger(option.minimumSelections) ||
    !Number.isInteger(option.maximumSelections) ||
    option.minimumSelections < 0 ||
    option.maximumSelections < 1 ||
    option.maximumSelections > 99 ||
    option.minimumSelections > option.maximumSelections
  )
    throw new Error('Revisa nombre, precio y límites de la opción.');
  if (editingId && !rows.some((row) => row.id === editingId))
    throw new Error('La opción ya no existe.');
  const value = { ...option, group, name, id: editingId || uuid() };
  const next = editingId
    ? rows.map((row) => (row.id === editingId ? value : { ...row }))
    : [...rows.map((row) => ({ ...row })), value];
  // A group's selection limits apply consistently to every option in that group.
  return next.map((row) =>
    row.group === group
      ? {
          ...row,
          minimumSelections: value.minimumSelections,
          maximumSelections: value.maximumSelections,
        }
      : row,
  );
}

export function previewProduct(product: any, selected: string[], quantity: number) {
  if (!Number.isInteger(quantity) || quantity < 1 || quantity > 99)
    return { error: 'Cantidad de 1 a 99.', total: 0 };
  if (!Number.isFinite(product.price) || product.price < 0)
    return { error: 'Revisa el precio base.', total: 0 };
  const ids = new Set(selected);
  if (
    selected.length !== ids.size ||
    selected.some((id) => !product.modifiers.some((m: any) => m.id === id))
  )
    return { error: 'Revisa las opciones seleccionadas.', total: 0 };
  for (const group of new Set<string>(product.modifiers.map((m: any) => m.group))) {
    const choices = product.modifiers.filter((m: any) => m.group === group);
    const count = choices.filter((m: any) => ids.has(m.id)).length;
    if (count < choices[0].minimumSelections || count > choices[0].maximumSelections)
      return {
        error: `Selecciona de ${choices[0].minimumSelections} a ${choices[0].maximumSelections} opciones de ${group}.`,
        total: 0,
      };
  }
  const extras = product.modifiers.filter((m: any) => ids.has(m.id));
  if (extras.some((m: any) => !Number.isFinite(m.price) || m.price < 0))
    return { error: 'Revisa los precios adicionales.', total: 0 };
  return {
    error: '',
    total:
      quantity *
      (Math.round(product.price * 100) +
        extras.reduce((sum: number, m: any) => sum + Math.round(m.price * 100), 0)),
  };
}
