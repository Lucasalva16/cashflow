import test from 'node:test';
import assert from 'node:assert/strict';
import {splitInstallments,ledgerFor,calculateBalance,convert,monthDueDate} from '../lib/domain/finance.js';
test('cuotas suman exactamente el total',()=>assert.equal(splitInstallments(100,3).reduce((a,b)=>a+b,0),100));
test('transferencia mueve saldo sin crear ingreso/gasto',()=>{const e=ledgerFor({kind:'transfer',amount:100,currency:'USD',paymentMethod:'transfer',accountId:'a',destinationAccountId:'b'});assert.equal(e.length,2);assert.equal(e[0].entryType,'debit');assert.equal(e[1].entryType,'credit');});
test('consumo con crédito no descuenta cuenta bancaria',()=>assert.deepEqual(ledgerFor({kind:'expense',amount:50,currency:'ARS',paymentMethod:'credit',cardId:'c'}),[]));
test('saldo derivado de apertura y ledger',()=>assert.equal(calculateBalance({id:'a',currency:'ARS',openingBalance:100},[{accountId:'a',entryType:'debit',amount:20,currency:'ARS'}]),80));
test('conversión usa cotización directa',()=>assert.equal(convert(10,'USD','ARS',{USD_ARS:1000}),10000));
test('fecha ajusta días inexistentes',()=>assert.equal(monthDueDate(2027,1,31),'2027-02-28'));
