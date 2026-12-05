import {test} from "node:test";
import assert from "node:assert/strict";
import {uuid,manilaDate,releaseWindow,withdrawalReason,pageNumber} from "../lib/portal/content-operations.ts";
test("exact UUID and missing/invalid rejected",()=>{assert.equal(uuid("12345678-1234-1234-1234-123456789abc"),"12345678-1234-1234-1234-123456789abc");for(const v of [null,"","123"," 12345678-1234-1234-1234-123456789abc"])assert.equal(uuid(v),null)});
test("Manila datetime exact and invalid date rejected",()=>{assert.equal(manilaDate("2026-12-05T20:00"),"2026-12-05T20:00+08:00");for(const v of ["2026-02-30T12:00","2026-12-05T24:00","2026-12-05T20:00Z",""])assert.equal(manilaDate(v),null)});
test("release bounds optional but ordered",()=>{assert.deepEqual(releaseWindow("",""),{from:null,until:null});assert.equal(releaseWindow("2026-12-06T10:00","2026-12-05T10:00"),null);assert.equal(releaseWindow("bad",""),null);assert.equal(releaseWindow("2026-12-05T10:00","2026-12-05T10:00"),null)});
test("withdrawal reason enumerated and pages bounded",()=>{assert.equal(withdrawalReason("rights"),"rights");assert.equal(withdrawalReason("unknown"),null);assert.equal(pageNumber("999999"),100000);assert.equal(pageNumber("0"),1);assert.equal(pageNumber("NaN"),1)});
