-- Lua owns form reads, calculations, presentation and export serialization.
local js=require "js"
local window,document=js.global,js.global.document
local function el(id) return document:getElementById(id) end
local function text(id,v) el(id).textContent=tostring(v) end
local options=js.new(window.Object); options.style="currency"; options.currency="USD"
local formatter=js.new(window.Intl.NumberFormat,"en-US",options)
local function money(v) return tostring(formatter:format(v)) end
local names={"condition","year","make","model","trim","vin","stock","trade_vin","odometer","mileage","price","msrp","fmv","down","trade","payoff","prior_balance","rebates","tax","lease_term","loan_term","apr","rate_mode","lease_rate","residual_mode","residual","lease_exempt","tax_down","down_tax_treatment","trade_tax_credit","rebate_tax_credit","loan_tax_treatment","include_excise","excise_override","contract_date","lease_first","loan_first","security","disposition","purchase_option","purchase_fee","excess_mileage","other_description","scenario"}
local numeric={"odometer","mileage","price","msrp","fmv","down","trade","payoff","prior_balance","rebates","tax","lease_term","loan_term","apr","lease_rate","residual","lease_exempt","security","disposition","purchase_fee","excess_mileage"}
local booleans={tax_down=true,trade_tax_credit=true,rebate_tax_credit=true,include_excise=true,purchase_option=true}
for _,f in ipairs(Finance.fee_definitions) do
    for _,suffix in ipairs({"","_treatment","_upfront","_taxable"}) do names[#names+1]=f.id..suffix end
    numeric[#numeric+1]=f.id; booleans[f.id.."_taxable"]=true
end
local today=js.new(window.Date)
el("contract_date").value=string.format("%04d-%02d-%02d",today:getFullYear(),today:getMonth()+1,today:getDate())
local original={}
for _,name in ipairs(names) do original[name]=booleans[name] and el(name).checked or tostring(el(name).value) end
-- Store booleans explicitly: Lua's and/or idiom cannot retain false.
for name in pairs(booleans) do original[name]=el(name).checked end
local outputs={}
local nodes=document:querySelectorAll("[data-output]")
for i=0,nodes.length-1 do outputs[#outputs+1]=tostring(nodes[i].id) end
local last_rate_mode,last_residual_mode="mf","percent"
local last_data,last_result,last_key
local scenario_keys={"lease_monthly","lease_biweekly","lease_weekly","loan_monthly","loan_biweekly","loan_weekly"}
local scenario_labels={lease_monthly="Monthly lease",lease_biweekly="Bi-weekly lease",lease_weekly="Weekly lease",loan_monthly="Monthly loan",loan_biweekly="Bi-weekly loan",loan_weekly="Weekly loan"}
local input_groups={}
for _,name in ipairs({"condition","year","make","model","trim","vin","stock","odometer","trade_vin","prior_balance"}) do input_groups[name]="vehicle-details" end
for _,name in ipairs({"tax","fmv","loan_tax_treatment","down_tax_treatment","tax_down","trade_tax_credit","rebate_tax_credit","lease_exempt","include_excise","excise_override"}) do input_groups[name]="tax-details" end
for _,name in ipairs({"security","disposition","excess_mileage","purchase_option","purchase_fee"}) do input_groups[name]="lease-end-details" end
for _,f in ipairs(Finance.fee_definitions) do for _,suffix in ipairs({"","_treatment","_upfront","_taxable"}) do input_groups[f.id..suffix]="fees-details" end end
input_groups.other_description="fees-details"
local function clear()
    for _,id in ipairs(outputs) do text(id,"—") end
    for _,key in ipairs(scenario_keys) do
        local button=el("select-"..key:gsub("_","-")); button.disabled=true; button:setAttribute("aria-pressed","false")
    end
    for _,id in ipairs({"vehicle-input-summary","fees-input-summary","tax-input-summary","lease-end-input-summary"}) do text(id,"Review inputs") end
    text("reconciliation-status","Complete valid inputs to reconcile this scenario.")
    el("export-json").disabled=true; el("export-csv").disabled=true
    el("lease-error").hidden=true; el("loan-error").hidden=true
    el("selected-error").hidden=true
    for _,kind in ipairs({"lease","loan"}) do
        el(kind.."-preview-error").hidden=true
        el(kind.."-preview-table").hidden=true
    end
    last_data,last_result,last_key=nil,nil,nil
end
local function read()
    local d={}
    for _,name in ipairs(names) do
        if booleans[name] then d[name]=el(name).checked else d[name]=tostring(el(name).value) end
    end
    for _,name in ipairs(numeric) do
        local node=el(name); local n=(name=="purchase_fee" and not d.purchase_option) and 0 or tonumber(d[name])
        if not n or not node:checkValidity() then return nil,"Enter a valid "..tostring(node:getAttribute("data-label"))..".",name end
        d[name]=n
    end
    d.items={}
    for _,f in ipairs(Finance.fee_definitions) do
        local split=d[f.id.."_treatment"]=="split"
        local upfront=split and tonumber(d[f.id.."_upfront"]) or 0
        if split and (not upfront or not el(f.id.."_upfront"):checkValidity()) then return nil,"Enter the upfront portion of "..f.label..".",f.id.."_upfront" end
        if split and upfront>d[f.id] then return nil,"The upfront portion of "..f.label.." cannot exceed its price.",f.id.."_upfront" end
        table.insert(d.items,{id=f.id,label=f.id=="other" and d.other_description~="" and d.other_description or f.label,
            amount=d[f.id],treatment=d[f.id.."_treatment"],upfront=upfront,taxable=d[f.id.."_taxable"]})
        -- Canonical export uses the item array rather than duplicated fee controls.
        d[f.id]=nil; d[f.id.."_treatment"]=nil; d[f.id.."_upfront"]=nil; d[f.id.."_taxable"]=nil
    end
    if d.include_excise and d.excise_override~="" then
        local n=tonumber(d.excise_override)
        if not n or not el("excise_override"):checkValidity() then return nil,"Enter a nonnegative excise override, or leave it blank.","excise_override" end
        d.excise_override=n
    else d.excise_override=nil end
    local err=Finance.validate(d); if err then return nil,err end
    return d
end
local function setmoney(values) for id,v in pairs(values) do text(id,money(v)) end end
local function render_previews(o,key)
    local frequency=key:match("_(.+)$")
    for _,kind in ipairs({"lease","loan"}) do
        local preview_key=kind.."_"..frequency
        local s=o.scenarios[preview_key]
        text(kind.."-preview-title",scenario_labels[preview_key].." schedule")
        el(kind.."-preview-error").hidden=s~=nil
        el(kind.."-preview-table").hidden=not s
        if s then
            local period=s.frequency==12 and "per month" or s.frequency==26 and "every 2 weeks" or "per week"
            text(kind.."-preview-meta",s.count.." payments · "..money(s.payment).." "..period)
            for i,n in ipairs({1,2,3,s.count-1,s.count}) do
                local row=s.schedule[n]
                text(kind.."-schedule-number-"..i,row.number)
                text(kind.."-schedule-date-"..i,row.date)
                text(kind.."-schedule-payment-"..i,money(row.payment))
                text(kind.."-schedule-extra-"..i,money(kind=="lease" and row.tax or row.balance))
            end
        else
            text(kind.."-preview-meta","Unavailable for these inputs")
            text(kind.."-preview-error",o.scenario_errors[preview_key] or o[kind.."_error"] or "Review this deal structure.")
        end
    end
end
local function render()
    el("excise_override").disabled=not el("include_excise").checked
    el("purchase_fee").disabled=not el("purchase_option").checked
    for _,f in ipairs(Finance.fee_definitions) do el(f.id.."_upfront").disabled=tostring(el(f.id.."_treatment").value)~="split" end
    local d,err,invalid_field=read()
    el("input-error").hidden=not err
    if err then
        clear(); text("input-error",err); text("status","Check inputs")
        if invalid_field and input_groups[invalid_field] then el(input_groups[invalid_field]).open=true end
        return
    end
    local o,e=Finance.calculate(d)
    if not o then clear(); el("input-error").hidden=false; text("input-error",e); text("status","Check inputs"); return end
    clear()
    local title=(d.year.." "..d.make.." "..d.model.." "..d.trim):gsub("^%s+",""):gsub("%s+$","")
    text("vehicle-title",title~="" and title or "Your vehicle")
    text("vehicle-meta",money(d.price).." selling price · "..d.mileage.." lease mi/year")
    text("vehicle-input-summary",(title~="" and title or "Vehicle details")..(d.prior_balance>0 and " · "..money(d.prior_balance).." other debt" or ""))
    text("tax-input-summary",d.tax.."% sales tax · Lease excise "..(d.include_excise and "included" or "off"))
    text("lease-end-input-summary",money(d.security).." deposit · "..(o.buyout and money(o.buyout).." purchase option" or "No purchase option"))
    local selected_is_lease=d.scenario:match("^lease")~=nil
    local selected_fees=selected_is_lease and o.lease_fees or o.loan_fees
    text("fees-input-summary",(selected_is_lease and "Lease: " or "Loan: ")..money(selected_fees.financed).." financed · "..money(selected_fees.upfront).." upfront")
    text("net-equity",money(o.equity))
    for _,key in ipairs(scenario_keys) do
        local s=o.scenarios[key]; local id=key:gsub("_","-")
        local button=el("select-"..id)
        button.disabled=not s
        button:setAttribute("aria-pressed",key==d.scenario and "true" or "false")
        if s then
            text(id,money(s.payment)); text(id.."-count",s.count.." payments")
        elseif o.scenario_errors[key] then
            text(id.."-count",o.scenario_errors[key])
        end
    end
    if o.lease_error then el("lease-error").hidden=false; text("lease-error",o.lease_error) end
    if o.loan_error then el("loan-error").hidden=false; text("loan-error",o.loan_error) end
    render_previews(o,d.scenario)
    local key=d.scenario; local s=o.scenarios[key]; local is_lease=key:match("^lease")~=nil
    el("lease-ledger").hidden=not is_lease; el("loan-ledger").hidden=is_lease
    if not s then
        el("selected-error").hidden=false
        text("selected-error",o.scenario_errors[key] or (is_lease and o.lease_error or o.loan_error) or "Review the selected scenario.")
        text("reconciliation-status","The selected scenario is unavailable. Other valid scenarios can still be inspected and exported.")
        text("status","Review selected scenario"); return
    end
    local si=s.signing
    text("selected-scenario-name",scenario_labels[key])
    text("selected-payment",money(s.payment)); text("selected-payment-count",s.count.." payments · "..(s.frequency==12 and "per month" or s.frequency==26 and "every 2 weeks" or "per week"))
    text("selected-total",money(s.total)); text("selected-final",money(s.final))
    setmoney({["selected-cash"]=si.cash,["selected-first"]=si.first_payment,["selected-remaining-total"]=s.remaining_total,
        ["selected-interest"]=is_lease and s.total_rent or s.interest,
        ["trade-gross"]=d.trade,["trade-payoff"]=d.payoff,["trade-positive"]=o.positive_equity,["trade-negative"]=o.negative_equity,
        ["trade-prior"]=o.prior_balance,["trade-rolled"]=o.rolled_prior_balance,
        ["signing-down"]=si.cash_down,["signing-trade-reduction"]=si.trade,["signing-rebate-reduction"]=si.rebates,
        ["signing-fees"]=si.upfront_items,["signing-tax"]=si.upfront_tax,["signing-deposit"]=si.deposit,["signing-first"]=si.first_payment,
        ["signing-required"]=si.total,["signing-cash"]=si.cash,["signing-trade"]=si.trade,["signing-rebate"]=si.rebates,
        ["signing-sources"]=si.sources,["signing-difference"]=si.difference})
    text("selected-first-date",s.first_due); text("selected-last-date",s.last_due); text("selected-remaining",s.remaining_count)
    if is_lease then
        setmoney({["lease-price"]=d.price,["lease-financed"]=o.lease_fees.financed,["lease-cap-tax"]=o.capitalized_tax,
            ["lease-prior"]=o.rolled_prior_balance,["lease-gross"]=o.gross,["lease-down"]=d.down,["lease-trade"]=o.positive_equity,
            ["lease-rebate"]=d.rebates,["lease-cap"]=o.cap,["lease-residual"]=o.residual,
            ["lease-depreciation"]=s.total_depreciation,["lease-rent"]=s.total_rent,["lease-base-total"]=s.total_base,
            ["lease-base"]=s.base,["lease-tax"]=s.tax,["lease-excise"]=s.excise,["lease-payment"]=s.payment,
            ["lease-excise-total"]=s.total_excise,["lease-return-total"]=s.return_path_total})
        text("lease-buyout",o.buyout and money(o.buyout) or "No purchase option")
    else
        local li=o.loan_itemization
        setmoney({["loan-price"]=li.vehicle,["loan-tax-basis"]=o.loan_tax_basis,["loan-tax"]=li.sales_tax,
            ["loan-service"]=li.service,["loan-officials"]=li.officials,["loan-gap"]=li.gap,["loan-vsi"]=li.vsi,
            ["loan-other"]=li.other,["loan-prior"]=li.prior_balance,["loan-charges"]=li.total_charges,
            ["loan-cash-credit"]=li.customer_cash_credit,["loan-trade-credit"]=li.trade_credit,["loan-rebate-credit"]=li.rebate_credit,
            ["loan-principal"]=o.principal,["loan-financed-tax"]=o.loan_financed_tax,["loan-upfront-tax"]=o.loan_upfront_tax,
            ["loan-finance-charge"]=s.finance_charge,["loan-payments"]=s.total,["loan-sale-price"]=s.total_sale_price_candidate})
    end
    for _,f in ipairs(Finance.fee_definitions) do el("alloc-"..f.id.."-row").hidden=not is_lease and f.id=="acquisition" end
    local fees=is_lease and o.lease_fees or o.loan_fees
    for _,f in ipairs(fees.items) do
        text("alloc-"..f.id.."-label",f.label)
        setmoney({["alloc-"..f.id.."-amount"]=f.amount,["alloc-"..f.id.."-financed"]=f.financed,["alloc-"..f.id.."-upfront"]=f.upfront})
    end
    local matches=si.difference==0 and s.rounding_difference==0
    for _,v in pairs(o.reconciliation) do if v~=0 then matches=false end end
    text("reconciliation-status",matches and "✓ Allocations, balance and signing funds reconcile. Contract mapping requires review." or "Reconciliation difference — review this scenario.")
    el("export-json").disabled=not matches; el("export-csv").disabled=not matches
    last_data,last_result,last_key=d,o,key
    text("status",(o.lease_error or o.loan_error) and "Review deal structure" or "Updated live")
end
for _,key in ipairs(scenario_keys) do
    el("select-"..key:gsub("_","-")):addEventListener("click",function()
        el("scenario").value=key
        render()
    end)
end
for _,name in ipairs(names) do
    el(name):addEventListener("input",render)
    if name~="rate_mode" and name~="residual_mode" then el(name):addEventListener("change",render) end
end
el("rate_mode"):addEventListener("change",function()
    local mode=tostring(el("rate_mode").value); local v=tonumber(el("lease_rate").value) or 0
    if mode~=last_rate_mode then v=mode=="apr" and v*2400 or v/2400; el("lease_rate").value=mode=="mf" and string.format("%.6f",v) or string.format("%.4f",v) end
    last_rate_mode=mode; el("lease_rate").max=mode=="mf" and ".1" or "100"; el("lease_rate").step=mode=="mf" and ".000001" or ".0001"
    text("rate-hint",mode=="mf" and "Money factor × 2,400 is an approximate rate, not a legal APR." or "Converted to money factor using rate ÷ 2,400; not a legal APR.")
    render()
end)
el("residual_mode"):addEventListener("change",function()
    local mode=tostring(el("residual_mode").value); local v=tonumber(el("residual").value) or 0; local msrp=tonumber(el("msrp").value) or 0
    if mode~=last_residual_mode then v=mode=="amount" and v*msrp/100 or (msrp>0 and v/msrp*100 or 0); el("residual").value=tostring(Finance.round(v)) end
    last_residual_mode=mode; el("residual").max=mode=="percent" and "100" or "10000000"; render()
end)
el("reset"):addEventListener("click",function()
    for _,name in ipairs(names) do if booleans[name] then el(name).checked=original[name] else el(name).value=original[name] end end
    last_rate_mode,last_residual_mode="mf","percent"
    el("lease_rate").max=".1"; el("lease_rate").step=".000001"; el("residual").max="100"
    text("rate-hint","Money factor × 2,400 is an approximate rate, not a legal APR."); render()
end)
el("export-json"):addEventListener("click",function()
    if not last_data then return end
    local snapshot=Finance.snapshot(last_data,last_result,last_key)
    local stamp=js.new(window.Date); snapshot.calculated_at_utc=tostring(stamp:toISOString())
    window:downloadDeal(Finance.json(snapshot),"auto-use-"..last_key..".json","application/json")
end)
el("export-csv"):addEventListener("click",function()
    if not last_data then return end
    local s=last_result.scenarios[last_key]; local lease=last_key:match("^lease")~=nil
    local lines={lease and "Payment,Due date,Base,Sales tax,Excise,Total" or "Payment,Due date,Principal,Interest,Payment total,Remaining balance"}
    for _,r in ipairs(s.schedule) do
        local row=lease and {r.number,r.date,r.base,r.tax,r.excise,r.payment} or {r.number,r.date,r.principal,r.interest,r.payment,r.balance}
        local cells={}; for i,v in ipairs(row) do cells[i]=type(v)=="number" and (i==1 and tostring(v) or string.format("%.2f",v)) or v end
        lines[#lines+1]=table.concat(cells,",")
    end
    window:downloadDeal(table.concat(lines,"\r\n"),"auto-use-"..last_key.."-schedule.csv","text/csv")
end)
el("print"):addEventListener("click",function() window:print() end)
el("deal-form"):addEventListener("submit",function(_,event) event:preventDefault(); render() end)
el("runtime-warning").hidden=true; el("print").disabled=false; el("reset").disabled=false
render()

