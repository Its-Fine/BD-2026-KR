import { passwordHash } from './password.js';
import { registerClient } from '../repositories/intake.repository.js';

export function invalid(message = 'Проверьте обязательные поля и формат данных.') {
  throw Object.assign(new Error(message), { statusCode: 400 });
}

export function field(value, max, optional = false) {
  if (optional && (value == null || value === '')) return null;
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max) invalid();
  return value.trim();
}

export async function createClient(data = {}) {
  const kind = field(data.kind, 30);
  const legal = kind === 'Юридическое лицо';
  if (!legal && kind !== 'Физическое лицо') invalid();
  const phone = field(data.phone, 25).replace(/[+()\s-]/g, '');
  if (!/^\d{10,11}$/.test(phone)) invalid('Введите 10 или 11 цифр телефона.');
  if (typeof data.password !== 'string' || data.password.length < 12 || data.password.length > 128) {
    invalid('Пароль должен содержать от 12 до 128 символов.');
  }
  const record = {
    kind, phone, login: field(data.login, 100), surname: field(data.surname, 30),
    firstName: field(data.firstName, 30), middleName: field(data.middleName, 30, true),
    company: legal ? field(data.company, 200) : null, taxId: legal ? field(data.taxId, 10) : null,
    address: field(data.address, 250, true),
  };
  record.hash = await passwordHash(data.password);
  try {
    return await registerClient(record);
  } catch (error) {
    if ([2601, 2627].includes(error.number)) {
      throw Object.assign(new Error('Телефон или логин уже используется. Если СТО уже создала запись, войдите с полученным логином или обратитесь в СТО.'), { statusCode: 409 });
    }
    if (error.number === 547) invalid('Проверьте реквизиты организации. ИНН / ЕДРПОУ должен содержать 8 или 10 цифр.');
    throw Object.assign(new Error('Не удалось зарегистрировать клиента.'), { statusCode: 503 });
  }
}
