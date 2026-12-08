-- All deal math lives here. Dollars are rounded to cents at allocation and
-- schedule boundaries. Rates use percentage points; money factor is decimal.
Finance = {version="2.1.0", schema="auto-use.deal.v2"}
Finance.frequencies = {12,26,52}
Finance.frequency_keys = {[12]="monthly",[26]="biweekly",[52]="weekly"}
function Finance.round(v)
    if v < 0 then return -Finance.round(-v) end
    return math.floor(v * 100 + 0.5 + 1e-7) / 100
end
local R = Finance.round
local function finite(v) return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function sum(t, key) local n=0; for _,v in ipairs(t) do n=n+v[key] end; return R(n) end
Finance.fee_definitions = {
    {id="doc",label="Documentation fee"}, {id="title",label="Title fee"},
    {id="registration",label="Registration"}, {id="inspection",label="State inspection"},
    {id="license",label="License fee"}, {id="gap",label="GAP"},
    {id="service",label="Service contract"}, {id="warranty",label="Extended warranty"},
    {id="vsi",label="VSI"}, {id="maintenance",label="Maintenance protection"},
    {id="other",label="Other item"}, {id="acquisition",label="Acquisition fee",lease_only=true}
}
local function leap(y) return y%400==0 or (y%4==0 and y%100~=0) end
local function monthdays(y,m) return ({31,leap(y) and 29 or 28,31,30,31,30,31,31,30,31,30,31})[m] end
function Finance.date(s)
    if type(s)~="string" then return nil end
    local y,m,d=s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    y,m,d=tonumber(y),tonumber(m),tonumber(d)
    if not y or y<1900 or y>2200 or m<1 or m>12 or d<1 or d>monthdays(y,m) then return nil end
    return y,m,d
end
function Finance.due_date(date, frequency, offset)
    assert(Finance.frequency_keys[frequency],"Unsupported frequency")
    local y,m,d=Finance.date(date)
    if frequency==12 then
        local idx=y*12+m-1+offset; y=math.floor(idx/12); m=idx%12+1
        d=math.min(d,monthdays(y,m))
    else
        d=d+offset*(frequency==26 and 14 or 7)
        while d>monthdays(y,m) do d=d-monthdays(y,m); m=m+1; if m==13 then y=y+1; m=1 end end
    end
    return string.format("%04d-%02d-%02d",y,m,d)
end
-- Nominal APR, equal regular periods, cents interest, adjusted final payment.
-- At-signing uses annuity-due pricing and zero interest for the first payment.
function Finance.loan(principal, apr, months, frequency, at_signing, date)
    local n=months*frequency/12
    assert(n==math.floor(n) and n>0,"Term must produce a whole payment count")
    n=math.floor(n)
    assert(Finance.frequency_keys[frequency],"Unsupported frequency")
    local r=apr/100/frequency
    local p=principal==0 and 0 or r==0 and principal/n or principal*r/(1-(1+r)^(-n))
    if at_signing then p=p/(1+r) end
    p=R(p)
    local balance,total,interest_total=principal,0,0
    local schedule={}
    for i=1,n do
        local interest=(i==1 and at_signing) and 0 or R(balance*r)
        local due=R(balance+interest)
        local paid=i==n and due or math.min(p,due)
        balance=R(due-paid); total=R(total+paid); interest_total=R(interest_total+interest)
        table.insert(schedule,{number=i,date=Finance.due_date(date or "2026-01-01",frequency,i-(at_signing and 1 or 0)),payment=paid,interest=interest,principal=R(paid-interest),balance=balance})
    end
    return {payment=p,count=n,total=total,interest=interest_total,final=schedule[n].payment,
        first=schedule[1].payment,first_due=schedule[1].date,last_due=schedule[n].date,
        first_at_signing=at_signing or false,schedule=schedule,frequency=frequency,ending_balance=balance}
end

-- Calendar-year excise estimate, not an actual tax bill/abatement calculation.
function Finance.excise(msrp,model_year,date,months,override)
    if override~=nil then return {monthly=R(override),total=R(override*months),overridden=true} end
    local y,m=Finance.date(date); local remaining,total=months,0; local years={}
    while remaining>0 do
        local count=math.min(remaining,13-m); local age=y-model_year
        local pct=age==-1 and .50 or age==0 and .90 or age==1 and .60 or age==2 and .40 or age==3 and .25 or .10
        local amount=math.max(5,R(msrp*pct*.025*count/12))
        table.insert(years,{year=y,months=count,valuation_percent=pct*100,amount=amount})
        total=R(total+amount); remaining=remaining-count; y=y+1; m=1
    end
    return {monthly=R(total/months),total=total,overridden=false,years=years}
end

function Finance.validate(d)
    local fields={"price","msrp","fmv","down","trade","payoff","prior_balance","rebates","tax","lease_term","loan_term","apr","lease_rate","residual","lease_exempt","security","disposition","purchase_fee","excess_mileage"}
    for _,k in ipairs(fields) do
        if not finite(d[k]) or d[k]<0 or d[k]>10000000 then return "Enter a valid nonnegative "..k:gsub("_"," ").."." end
    end
    if d.price<=0 then return "Selling price must be greater than zero." end
    if d.tax>100 or d.apr>100 then return "Tax rate and loan APR must be between 0 and 100%." end
    if not Finance.date(d.contract_date) then return "Enter a valid contract date." end
    for _,k in ipairs({"lease_term","loan_term"}) do
        if d[k]<12 or d[k]>96 or d[k]%3~=0 then return "Terms must be 12–96 months in multiples of 3 for whole weekly payment counts." end
    end
    if d.rate_mode~="mf" and d.rate_mode~="apr" then return "Select a lease rate method." end
    if d.lease_rate>(d.rate_mode=="mf" and .1 or 100) then return "Check the lease rate or money factor." end
    if d.residual_mode~="amount" and d.residual_mode~="percent" then return "Select a residual method." end
    if d.residual_mode=="percent" and (d.residual>100 or d.msrp<=0) then return "Residual percentage requires a positive MSRP and a percentage of 0–100." end
    if d.lease_first~="signing" and d.lease_first~="next" then return "Select lease first-payment timing." end
    if d.loan_first~="signing" and d.loan_first~="next" then return "Select loan first-payment timing." end
    if d.down_tax_treatment~="upfront" and d.down_tax_treatment~="financed" then return "Select lease cash-down tax treatment." end
    if d.loan_tax_treatment~="upfront" and d.loan_tax_treatment~="financed" then return "Select loan vehicle-tax treatment." end
    if d.include_excise then
        if d.excise_override~=nil then
            if not finite(d.excise_override) or d.excise_override<0 or d.excise_override>100000 then return "Enter a valid monthly excise override." end
        else
            local y=Finance.date(d.contract_date); local my=tonumber(d.year)
            if not my or my%1~=0 or my<1900 or my>y+1 or d.msrp<=0 then return "Automatic excise requires original MSRP and a valid model year." end
        end
    end
    local monetary={"price","msrp","fmv","down","trade","payoff","prior_balance","rebates","lease_exempt","security","disposition","purchase_fee"}
    for _,k in ipairs(monetary) do if math.abs(d[k]-R(d[k]))>0.000001 then return "Enter dollars and cents for "..k:gsub("_"," ").."." end end
    local known={}; for _,f in ipairs(Finance.fee_definitions) do known[f.id]=true end
    local seen={}; for _,f in ipairs(d.items or {}) do
        if not known[f.id] then return "Unknown fee identifier." end
        if seen[f.id] then return "Duplicate fee identifier." end; seen[f.id]=true
        if not finite(f.amount) or f.amount<0 or f.amount>10000000 then return "Check the amount for "..tostring(f.id).."." end
        if math.abs(f.amount-R(f.amount))>0.000001 then return "Enter dollars and cents for "..f.id.."." end
        if f.treatment~="financed" and f.treatment~="upfront" and f.treatment~="split" then return "Select how "..f.id.." is paid." end
        if f.treatment=="split" and (not finite(f.upfront) or f.upfront<0 or f.upfront>f.amount) then return "The upfront portion of "..f.id.." must be between zero and its price." end
        if f.treatment=="split" and math.abs(f.upfront-R(f.upfront))>0.000001 then return "Enter dollars and cents for the upfront portion." end
    end
end

function Finance.fees(items,is_lease,tax)
    local f={financed=0,upfront=0,upfront_tax=0,financed_tax=0,by_id={},financed_by_id={},upfront_by_id={},items={}}
    for _,v in ipairs(items) do
        if is_lease or v.id~="acquisition" then
            local amount=R(v.amount); local upfront=v.treatment=="upfront" and amount or v.treatment=="split" and R(v.upfront) or 0
            local financed=R(amount-upfront)
            local ut=v.taxable and R(upfront*tax/100) or 0
            local ft=(not is_lease and v.taxable) and R(financed*tax/100) or 0
            table.insert(f.items,{id=v.id,label=v.label or v.id,amount=amount,upfront=upfront,financed=financed,upfront_tax=ut,financed_tax=ft,taxable=v.taxable or false})
            f.by_id[v.id]=amount; f.financed_by_id[v.id]=financed; f.upfront_by_id[v.id]=upfront
            f.financed=R(f.financed+financed); f.upfront=R(f.upfront+upfront)
            f.upfront_tax=R(f.upfront_tax+ut); f.financed_tax=R(f.financed_tax+ft)
        end
    end
    return f
end

local function lease_schedule(d,cap,residual,mf,excise,frequency)
    local n=d.lease_term*frequency/12
    assert(n==math.floor(n),"Term must produce a whole payment count")
    n=math.floor(n)
    local depreciation=R(cap-residual); local rent=R((cap+residual)*mf*d.lease_term)
    local function regular_amount(total)
        local p=R(total/n)
        -- Do not collect more than the entire allowance before the last payment.
        if R(p*(n-1))>total then p=math.floor(total/n*100+1e-7)/100 end
        return p
    end
    local total_base=R(depreciation+rent); local base=regular_amount(total_base)
    local exempt=R(d.lease_exempt*12/frequency)
    -- An exemption greater than a payment is an invalid scenario, not a silent clamp.
    if exempt>base then return nil,"The lease tax-exempt portion exceeds the base payment." end
    local excise_regular=regular_amount(excise.total)
    local tax=R((base-exempt)*d.tax/100)
    local regular=R(base+tax+excise_regular); local schedule={}
    for i=1,n do
        local b=i==n and R(total_base-base*(n-1)) or base
        local e=i==n and R(excise.total-excise_regular*(n-1)) or excise_regular
        if b<0 or e<0 then return nil,"The amount is too small for this rounded payment schedule." end
        local t=R(math.max(0,b-exempt)*d.tax/100)
        table.insert(schedule,{number=i,date=Finance.due_date(d.contract_date,frequency,i-(d.lease_first=="signing" and 1 or 0)),base=b,tax=t,excise=e,payment=R(b+t+e)})
    end
    return {frequency=frequency,count=n,payment=regular,base=base,tax=tax,excise=excise_regular,
        total_depreciation=depreciation,total_rent=rent,total_base=total_base,
        total_tax=sum(schedule,"tax"),total_excise=sum(schedule,"excise"),total=sum(schedule,"payment"),
        final=schedule[n].payment,first=schedule[1].payment,first_due=schedule[1].date,last_due=schedule[n].date,
        first_at_signing=d.lease_first=="signing",schedule=schedule}
end

function Finance.calculate(d)
    local err=Finance.validate(d); if err then return nil,err end
    -- Inputs passed from the UI already have cent precision. Normalize direct callers too.
    local equity=R(d.trade-d.payoff); local positive=math.max(0,equity); local negative=math.max(0,-equity)
    local prior=R(d.prior_balance); local rolled=R(negative+prior)
    local lf=Finance.fees(d.items,true,d.tax); local nf=Finance.fees(d.items,false,d.tax)
    local down_tax=d.tax_down and R(d.down*d.tax/100) or 0
    local cap_tax=d.down_tax_treatment=="financed" and down_tax or 0
    local lease_upfront_tax=R(lf.upfront_tax+down_tax-cap_tax)
    local gross=R(d.price+lf.financed+rolled+cap_tax)
    local reduction=R(d.down+positive+d.rebates); local cap=R(gross-reduction)
    local residual=R(d.residual_mode=="percent" and d.msrp*d.residual/100 or d.residual)
    local tax_basis=R(math.max(0,math.max(d.price,d.fmv)-(d.trade_tax_credit and d.trade or 0)-(d.rebate_tax_credit and d.rebates or 0)))
    local vehicle_tax=R(tax_basis*d.tax/100)
    local financed_tax=R(nf.financed_tax+(d.loan_tax_treatment=="financed" and vehicle_tax or 0))
    local upfront_tax=R(nf.upfront_tax+(d.loan_tax_treatment=="upfront" and vehicle_tax or 0))
    local principal=R(d.price+nf.financed+rolled+financed_tax-d.down-positive-d.rebates)
    local excise={monthly=0,total=0,overridden=false}
    if d.include_excise then excise=Finance.excise(d.msrp,tonumber(d.year),d.contract_date,d.lease_term,d.excise_override) end
    local o={equity=equity,positive_equity=positive,negative_equity=negative,prior_balance=prior,rolled_prior_balance=rolled,
        lease_fees=lf,loan_fees=nf,down_tax=down_tax,capitalized_tax=cap_tax,lease_upfront_tax=lease_upfront_tax,
        gross=gross,cap_reduction=reduction,cap=cap,residual=residual,loan_tax_basis=tax_basis,vehicle_tax=vehicle_tax,
        loan_financed_tax=financed_tax,loan_upfront_tax=upfront_tax,principal=principal,excise=excise,scenarios={},scenario_errors={}}
    o.buyout=d.purchase_option and R(residual+d.purchase_fee) or nil
    local mf=d.rate_mode=="mf" and d.lease_rate or d.lease_rate/2400; o.money_factor=mf
    local official_ids={"title","registration","inspection","license"}; local official=0
    for _,id in ipairs(official_ids) do official=official+(nf.by_id[id] or 0) end
    -- Semantic itemization: all purchased items plus equal upfront funding credit.
    o.loan_itemization={vehicle=R(d.price),sales_tax=R(vehicle_tax+nf.financed_tax+nf.upfront_tax),
        service=R((nf.by_id.service or 0)+(nf.by_id.warranty or 0)),officials=R(official),
        gap=nf.by_id.gap or 0,vsi=nf.by_id.vsi or 0,
        other=R((nf.by_id.doc or 0)+(nf.by_id.maintenance or 0)+(nf.by_id.other or 0)),prior_balance=rolled,
        customer_cash_credit=R(d.down+nf.upfront+upfront_tax),trade_credit=positive,rebate_credit=R(d.rebates)}
    local li=o.loan_itemization
    li.total_charges=R(li.vehicle+li.sales_tax+li.service+li.officials+li.gap+li.vsi+li.other+rolled)
    li.total_credits=R(li.customer_cash_credit+positive+d.rebates)
    li.amount_financed=R(li.total_charges-li.total_credits)
    o.reconciliation={lease_cap=R(gross-reduction-cap),loan_principal=R(li.amount_financed-principal),fee_allocation=R(lf.financed+lf.upfront-sum(lf.items,"amount"))}
    local function finish(s,key,is_lease)
        local fees=is_lease and lf or nf; local taxes=is_lease and lease_upfront_tax or upfront_tax
        local deposit=is_lease and R(d.security) or 0
        local first=s.first_at_signing and s.first or 0
        local cash=R(d.down+fees.upfront+taxes+deposit+first)
        local required=R(d.down+positive+d.rebates+fees.upfront+taxes+deposit+first)
        s.signing={cash=cash,trade=positive,rebates=R(d.rebates),total=required,deposit=deposit,first_payment=first,
            cash_down=R(d.down),upfront_items=fees.upfront,upfront_tax=taxes,sources=R(cash+positive+d.rebates)}
        s.signing.difference=R(required-s.signing.sources)
        s.remaining_count=s.count-(s.first_at_signing and 1 or 0)
        s.remaining_total=R(s.total-first)
        s.total_customer_cash=R(cash+s.remaining_total)
        s.cash_plus_trade_and_rebates=R(s.total_customer_cash+positive+d.rebates)
        if is_lease then
            s.return_path_total=R(required-deposit+s.remaining_total+d.disposition)
            s.calculation_method=s.frequency==12 and "monthly_money_factor" or s.frequency.."_period_conversion_of_monthly_money_factor"
            s.rounding_difference=R(s.total_base+s.total_tax+s.total_excise-s.total)
        else
            s.finance_charge=s.interest -- No prepaid finance-charge classification is inferred.
            s.total_sale_price_candidate=R(s.total+li.total_credits)
            s.calculation_method="nominal_apr_equal_periods_cents_interest_adjusted_final"
            s.rounding_difference=R(principal+s.interest-s.total)
        end
        o.scenarios[key]=s
    end
    if cap<residual then o.lease_error="Adjusted capitalized cost is below the residual. Review reductions or residual; negative depreciation is not modeled."
    else
        for _,freq in ipairs(Finance.frequencies) do
            local key="lease_"..Finance.frequency_keys[freq]
            if d.lease_term*freq/12%1~=0 then
                o.scenario_errors[key]="Bi-weekly leases require a term in multiples of 6 months for a whole payment count."
            else
                local s,e=lease_schedule(d,cap,residual,mf,excise,freq)
                if s then finish(s,key,true) else o.scenario_errors[key]=e end
            end
        end
    end
    if principal<0 then o.loan_error="Credits exceed the loan charges. Reduce cash down, rebates, or trade credit."
    else
        for _,freq in ipairs(Finance.frequencies) do
            local key="loan_"..Finance.frequency_keys[freq]
            if d.loan_term*freq/12%1~=0 then
                o.scenario_errors[key]="Bi-weekly loans require a term in multiples of 6 months for a whole payment count."
            else
                finish(Finance.loan(principal,d.apr,d.loan_term,freq,d.loan_first=="signing",d.contract_date),key,false)
            end
        end
    end
    return o
end

-- JSON is a transfer format, never a second calculation implementation.
local function quote(s)
    return '"'..s:gsub('[%z\1-\31\\"]',function(c)
        return ({['"']='\\"',['\\']='\\\\',['\n']='\\n',['\r']='\\r',['\t']='\\t'})[c] or string.format('\\u%04x',string.byte(c))
    end)..'"'
end
function Finance.json(v)
    local t=type(v)
    if t=="nil" then return "null" elseif t=="boolean" then return v and "true" or "false"
    elseif t=="number" then assert(finite(v)); return string.format("%.12g",v)
    elseif t=="string" then return quote(v)
    elseif t=="table" then
        local parts={}; if #v>0 then for _,x in ipairs(v) do parts[#parts+1]=Finance.json(x) end; return "["..table.concat(parts,",").."]" end
        local keys={}; for k in pairs(v) do keys[#keys+1]=k end; table.sort(keys)
        for _,k in ipairs(keys) do parts[#parts+1]=quote(k)..":"..Finance.json(v[k]) end
        return "{"..table.concat(parts,",").."}"
    end
    error("Unsupported JSON value")
end
function Finance.snapshot(d,o,key)
    local s=o.scenarios[key]; if not s then return nil end
    local is_lease=key:match("^lease")~=nil
    return {schema=Finance.schema,engine_version=Finance.version,currency="USD",selected_scenario=key,
        contract_mapping_status="review_required",calculation_method=s.calculation_method,
        assumptions={tax="Editable explicit assumptions; no automatic jurisdiction determination",loan_interest="Equal regular periods, nominal APR; not actual/365 daily accrual or a legal APR solver",weekly="52 periods per year; weekly lease uses converted monthly money-factor charges",biweekly="26 periods per year, every 14 days; bi-weekly lease uses converted monthly money-factor charges; not twice monthly",timing="At signing or one regular period later; no irregular first period",lease_end="Purchase excludes buyout tax/title; return excludes unknown wear/mileage; deposit refund not assumed",disclosures="Contract field mapping, prepaid finance charges and program policy require review"},
        inputs=d,trade={gross_allowance=R(d.trade),payoff=R(d.payoff),positive_equity=o.positive_equity,negative_equity=o.negative_equity,additional_prior_obligation=o.prior_balance,total_prior_balance_financed=o.rolled_prior_balance},
        fees=is_lease and o.lease_fees or o.loan_fees,
        lease=is_lease and {gross_capitalized_cost=o.gross,capitalized_cost_reduction=o.cap_reduction,adjusted_capitalized_cost=o.cap,residual_value=o.residual,money_factor=o.money_factor,capitalized_tax=o.capitalized_tax,excise=o.excise,estimated_purchase_total_excluding_tax_title=o.buyout,disposition_fee=R(d.disposition),excess_mileage_rate=d.excess_mileage} or nil,
        loan=not is_lease and {amount_financed=o.principal,taxable_vehicle_basis=o.loan_tax_basis,vehicle_sales_tax=o.vehicle_tax,financed_tax=o.loan_financed_tax,upfront_tax=o.loan_upfront_tax,itemization=o.loan_itemization,quoted_nominal_apr=d.apr} or nil,
        payment=s,reconciliation=o.reconciliation}
end
