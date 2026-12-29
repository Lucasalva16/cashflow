export type Currency = 'ARS'|'USD'|'BRL';
export type EntryType = 'debit'|'credit';
export type PaymentMethod = 'debit'|'credit'|'transfer'|'cash'|'investment'|'none';
export type TxKind = 'income'|'expense'|'transfer'|'investment'|'debt_payment'|'debt_drawdown'|'receivable_collection'|'adjustment'|'card_payment';
export interface Account { id:string; currency:Currency; openingBalance:number; }
export interface LedgerEntry { accountId:string; entryType:EntryType; amount:number; currency:Currency; }
export interface TransactionInput { kind:TxKind; amount:number; currency:Currency; paymentMethod:PaymentMethod; accountId?:string; destinationAccountId?:string; cardId?:string; }
export interface Installment { number:number; amount:number; dueDate:string; }

export function assertPositiveAmount(n:number):void { if(!Number.isFinite(n)||n<=0) throw new Error('El importe debe ser mayor que cero.'); }
export function validateTransaction(input:TransactionInput, accounts:Account[]):void {
 assertPositiveAmount(input.amount);
 const byId=new Map(accounts.map(a=>[a.id,a]));
 if(input.kind==='transfer') {
  if(!input.accountId||!input.destinationAccountId) throw new Error('Una transferencia requiere cuenta de origen y destino.');
  if(input.accountId===input.destinationAccountId) throw new Error('Origen y destino deben ser cuentas diferentes.');
  const from=byId.get(input.accountId), to=byId.get(input.destinationAccountId);
  if(!from||!to) throw new Error('No se encontraron las cuentas seleccionadas.');
  if(from.currency!==input.currency) throw new Error('La moneda debitada debe coincidir con la moneda de origen.');
  return;
 }
 if(input.paymentMethod==='credit' && !input.cardId) throw new Error('Seleccioná la tarjeta de crédito.');
 if(['debit','cash','transfer','investment'].includes(input.paymentMethod) && !input.accountId) throw new Error('Seleccioná la cuenta afectada.');
 if(input.accountId) { const a=byId.get(input.accountId); if(!a) throw new Error('La cuenta seleccionada no existe.'); if(a.currency!==input.currency) throw new Error('La moneda del movimiento debe coincidir con la cuenta.'); }
}
export function ledgerFor(input:TransactionInput):LedgerEntry[] {
 assertPositiveAmount(input.amount);
 if(input.kind==='transfer') {
  if(!input.accountId||!input.destinationAccountId) throw new Error('Transferencia incompleta.');
  return [
   {accountId:input.accountId,entryType:'debit',amount:input.amount,currency:input.currency},
   {accountId:input.destinationAccountId,entryType:'credit',amount:input.amount,currency:input.currency},
  ];
 }
 if(input.paymentMethod==='credit') return []; // consumo crea obligación de tarjeta, no reduce banco
 if(input.kind==='income' && input.accountId) return [{accountId:input.accountId,entryType:'credit',amount:input.amount,currency:input.currency}];
 if(input.accountId && ['expense','investment','debt_payment','card_payment'].includes(input.kind)) return [{accountId:input.accountId,entryType:'debit',amount:input.amount,currency:input.currency}];
 return [];
}
export function calculateBalance(account:Account, entries:LedgerEntry[]):number {
 return account.openingBalance+entries.filter(e=>e.accountId===account.id).reduce((s,e)=>s+(e.entryType==='credit'?e.amount:-e.amount),0);
}
export function splitInstallments(total:number,count:number):number[] {
 assertPositiveAmount(total); if(!Number.isInteger(count)||count<1||count>120) throw new Error('Cantidad de cuotas inválida.');
 const cents=Math.round(total*100), base=Math.floor(cents/count), remainder=cents-base*count;
 return Array.from({length:count},(_,i)=>(base+(i===count-1?remainder:0))/100);
}
export function convert(amount:number,from:Currency,to:Currency,quotes:Partial<Record<`${Currency}_${Currency}`,number>>):number {
 if(from===to) return amount;
 const direct=quotes[`${from}_${to}`]; if(direct) return amount*direct;
 const inverse=quotes[`${to}_${from}`]; if(inverse) return amount/inverse;
 if(from!=='USD'&&to!=='USD') { const a=quotes[`${from}_USD`],b=quotes[`USD_${to}`]; if(a&&b)return amount*a*b; const bi=quotes[`${to}_USD`]; if(a&&bi)return amount*a/bi; }
 throw new Error(`Falta cotización ${from}/${to}.`);
}
export function monthDueDate(year:number,monthIndex:number,day:number):string {
 const last=new Date(Date.UTC(year,monthIndex+1,0)).getUTCDate();
 return `${year}-${String(monthIndex+1).padStart(2,'0')}-${String(Math.min(day,last)).padStart(2,'0')}`;
}
