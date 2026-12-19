local Utils = {}

function Utils.ResolveIndex(Data, Selector)
	if type(Selector) == "number" then
		if Selector % 1 ~= 0 or Selector < 1 or Selector > Data.Count then
			return nil
		end
		return Selector
	end

	if type(Selector) == "string" then
		return Data.KeyToIndex[Selector]
	end

	return nil
end

function Utils.RemoveIndex(Data, Index)
	local LastIndex = Data.Count
	if Index < 1 or Index > LastIndex then
		return
	end

	local RemovedKey = Data.Keys[Index]

	if Index ~= LastIndex then
		for _, Array in Data.Arrays do
			Array[Index] = Array[LastIndex]
			Array[LastIndex] = nil
		end
		Data.KeyToIndex[Data.Keys[Index]] = Index
	else
		for _, Array in Data.Arrays do
			Array[Index] = nil
		end
	end

	Data.KeyToIndex[RemovedKey] = nil
	Data.Keys[LastIndex] = nil
	Data.Count -= 1
end

return Utils
